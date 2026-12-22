import Std
import Init.Data.ByteArray.Lemmas

/- NEdit-style Editor, rewritten in Lean. Tcl/Tk supplies native widgets only.
   No Python code or Python runtime is used by this program. -/
@[extern "editor_tk_init"] opaque tkInit (gui : Bool) : IO Unit
@[extern "editor_is_main_thread"] opaque isMainThread : IO Bool
@[extern "editor_enable_gui_test_mode"] opaque enableGuiTestMode : IO Unit
@[extern "editor_startup_configured"] opaque startupConfigured : IO Bool
@[extern "editor_tk_call"] opaque tk (args : @& Array String) : IO String
@[extern "editor_tk_eval"] opaque tkEval (script : @& String) : IO String
@[extern "editor_tk_words"] opaque words (value : @& String) : IO (Array String)
@[extern "editor_tk_loop"] opaque tkLoop : IO Unit
@[extern "editor_atomic_write"] opaque atomicWriteNative (path : @& String) (data : @& ByteArray) (localOnly : Bool) (kind : UInt8) (userSave preferencesOn : Bool) : IO Unit
@[extern "editor_read_file"] opaque readFileNative (path : @& String) (limit : USize) (localOnly : Bool) : IO (Option ByteArray)
@[extern "editor_is_word"] opaque isWordChar (codepoint : UInt32) : Bool
@[extern "editor_kill_tree"] opaque killTree (pid : UInt32) : IO Unit

/- macOS, Windows or Linux, chosen at compile time for the native target. -/
-- The VeriApps release this source is for; About and --version show it (LIN-6).
-- Change it with each release tag (v1.4.3, ...).
def appRelease : String := "1.4.3"

def onMac : Bool := System.Platform.isOSX
def onWindows : Bool := System.Platform.isWindows

-- Explicit admission limits, not a claim about all native heap allocations.
def maxFileBytes : Nat := 16 * 1024 * 1024
def maxTextBytes : Nat := 8 * 1024 * 1024
def maxWindows : Nat := 4
def maxPanes : Nat := 2
def maxMacroBytes : Nat := 256 * 1024
def maxMacroEvents : Nat := 256
def maxShellBytes : Nat := 1024 * 1024
def maxMatches : Nat := 10000
initialize localMode : IO.Ref Bool ← IO.mkRef true
initialize exportUsed : IO.Ref Bool ← IO.mkRef false
initialize privateClipboard : IO.Ref String ← IO.mkRef ""

def admitted (used limit : Nat) : Bool := decide (used ≤ limit)
def budgetError : IO.Error := IO.userError "Resource limit exceeded. Your existing document has been kept."
def localError : IO.Error := IO.userError "Local mode is on, so Shell commands and Print are turned off: they could send your text outside LeanEdit. To use them, turn off Preferences > Local mode."
def withBudget {α : Type} (used limit : Nat) (body : IO α) : IO α :=
  if admitted used limit then body else throw budgetError

def withExport {α : Type} (localOnly : Bool) (body : IO α) : IO α :=
  if localOnly then throw localError else body

def fileAllowed (localOnly volumeLocal regular : Bool) (size : Nat) : Bool :=
  regular && (!localOnly || volumeLocal) && admitted size maxFileBytes

@[export editor_file_allowed] def nativeFileAllowed (localOnly volumeLocal regular : Bool)
    (size : USize) : Bool := fileAllowed localOnly volumeLocal regular size.toNat

-- All application-owned writes pass this policy; native IO repeats the check.
inductive FileWriteKind where
  | document | preferences | other
  deriving DecidableEq, BEq

def writeAllowed (kind : FileWriteKind) (userSave preferencesOn : Bool) : Bool :=
  match kind with
  | .document => userSave
  | .preferences => preferencesOn
  | .other => false

def writeKindTag : FileWriteKind → UInt8
  | .document => 0
  | .preferences => 1
  | .other => 2

@[export editor_write_allowed] def nativeWriteAllowed (kind : UInt8)
    (userSave preferencesOn : Bool) : Bool :=
  if kind == 0 then writeAllowed .document userSave preferencesOn
  else if kind == 1 then writeAllowed .preferences userSave preferencesOn
  else false

def withWritePermission {α : Type} (kind : FileWriteKind) (userSave preferencesOn : Bool)
    (body : IO α) : IO α :=
  if writeAllowed kind userSave preferencesOn then body
  else throw <| IO.userError "File write was not authorized by Save or enabled preferences."

def writeFileFor (kind : FileWriteKind) (userSave preferencesOn : Bool)
    (path : String) (bytes : ByteArray) : IO Unit :=
  withWritePermission kind userSave preferencesOn <|
    withBudget bytes.size maxFileBytes (do
      atomicWriteNative path bytes (← localMode.get) (writeKindTag kind) userSave preferencesOn)

-- This API represents an explicit document-save command, not an autosave.
def atomicWrite (path : String) (bytes : ByteArray) : IO Unit :=
  writeFileFor .document true false path bytes

def cmd (args : Array String) : IO Unit := do discard <| tk args
def script (value : String) : IO Unit := do discard <| tkEval value
def trim (s : String) : String := s.trimAscii.toString
def spaces (n : Nat) : String := String.ofList (List.replicate n ' ')
def join (xs : List String) (sep := "\n") : String := String.intercalate sep xs
def truth (s : String) : Bool := s == "1" || s == "true"
def number (s : String) : Nat := s.toNat?.getD 0
def charSlice (s : String) (a b : Nat) : String := String.ofList ((s.toList.drop a).take (b-a))
def leading (s : String) : String := String.ofList (s.toList.takeWhile (fun c => c == ' ' || c == '\t'))
/-- Preferred editor fonts on X11, first installed wins. Tk does not apply
    fontconfig's alias preferences, so "Monospace" alone can resolve to a
    Courier clone (e.g. Nimbus Mono PS) even when better faces exist. -/
def x11MonoFamilies : List String :=
  ["Adwaita Mono","DejaVu Sans Mono","Noto Sans Mono","Liberation Mono","Ubuntu Mono","Cascadia Mono"]
/-- Preferred editor fonts on Windows; Consolas ships with every supported release. -/
def windowsMonoFamilies : List String := ["Cascadia Mono","Consolas","Lucida Console"]
initialize monoFamilyCache : IO.Ref (Option String) ← IO.mkRef none
def monoFamily : IO String := do
  if onMac then return "Menlo"
  if let some family := (← monoFamilyCache.get) then return family
  let installed ← words (← tk #["font","families"])
  let family := if onWindows then (windowsMonoFamilies.find? installed.contains).getD "Courier New"
    else (x11MonoFamilies.find? installed.contains).getD "Monospace"
  monoFamilyCache.set (some family)
  return family
/-- Tk font description; the family is braced so multi-word names parse. -/
def monoFont (size : Nat) : IO String := return "{" ++ (← monoFamily) ++ "} " ++ toString size
/-- Read the clipboard or a selection. X11 Tk defaults to the legacy Latin-1
    STRING target, which garbles non-ASCII text copied from Wayland/GTK/Qt
    apps; request UTF8_STRING first and fall back for owners without it. -/
def selectionGet (args : Array String) : IO String := do
  if onMac then return ← tk args
  try tk (args ++ #["-type","UTF8_STRING"]) catch _ => tk args
/-- Modifiers that trigger editor shortcuts. Tk's Command modifier is the
    macOS Command key only on aqua; on X11 it is an unrelated modifier bit. -/
def shortcutModifiers : List String := if onMac then ["Control","Command"] else ["Control"]
def accelLabel (label : String) : String := if onMac then label else label.replace "Cmd" "Ctrl"

-- Preferences contain settings only: never document text, clipboard, searches or paths.
structure Preferences where
  saveFile : Bool := true
  wrapLines : Bool := false
  showStatus : Bool := true
  fontSize : Nat := 13
  deriving Inhabited, BEq

initialize preferences : IO.Ref Preferences ← IO.mkRef {}

def preferenceBit (b : Bool) : String := if b then "1" else "0"
def encodePreferences (p : Preferences) : ByteArray :=
  ("LeanEdit preferences v1\nsave=" ++ preferenceBit p.saveFile ++
   "\nwrap=" ++ preferenceBit p.wrapLines ++ "\nstatus=" ++ preferenceBit p.showStatus ++
   "\nfont=" ++ toString (max 6 (min 48 p.fontSize)) ++ "\n").toUTF8

def decodePreferences (bytes : ByteArray) : Except String Preferences := do
  let some value := String.fromUTF8? bytes | throw "Preferences are not valid UTF-8."
  let fields := value.splitOn "\n"
  if fields.length != 6 || fields[0]? != some "LeanEdit preferences v1" || fields[5]? != some "" then
    throw "Unrecognized preferences file. Defaults are being used."
  let get (index : Nat) (keyPrefix : String) : Except String String := do
    let value := fields[index]?.getD ""
    if !value.startsWith keyPrefix then throw "Invalid preference key."
    return (value.drop keyPrefix.length).toString
  let bit (value : String) : Except String Bool :=
    if value == "1" then .ok true else if value == "0" then .ok false else .error "Invalid preference flag."
  let saveFile ← bit (← get 1 "save=")
  let wrapLines ← bit (← get 2 "wrap=")
  let showStatus ← bit (← get 3 "status=")
  let some fontSize := (← get 4 "font=").toNat? | throw "Invalid font size."
  if fontSize < 6 || 48 < fontSize then throw "Font size is outside the supported range."
  return {saveFile,wrapLines,showStatus,fontSize}

/-- The preferences file below the home folder: macOS `~/Library/Preferences`, Linux `~/.config`. -/
def preferencesFilePath (home : String) : String :=
  ((System.FilePath.mk home) / (if onMac then "Library/Preferences/local.productivity.LeanEdit.preferences"
    else ".config/leanedit.preferences")).toString

@[export editor_preferences_path_allowed] def preferencesPathAllowed (path home : String) : Bool :=
  path == preferencesFilePath home

@[export editor_preferences_payload_allowed] def preferencesPayloadAllowed (bytes : ByteArray) : Bool :=
  match decodePreferences bytes with
  | .ok p => bytes == encodePreferences p
  | .error _ => false

def preferencesPath : IO String := do
  let some home ← IO.getEnv "HOME" | throw <| IO.userError "Cannot locate the preferences folder."
  return preferencesFilePath home

-- The eligibility flag is the old setting during the explicit ON→OFF transition.
-- OFF is written once while ON, then all later preference persistence is skipped.
def persistPreferencesWith (enabled : Bool) (p : Preferences) (writer : ByteArray → IO Unit) : IO Unit :=
  if enabled then writer (encodePreferences p) else pure ()

def storePreferences (enabled : Bool) (p : Preferences) : IO Unit :=
  persistPreferencesWith enabled p fun bytes => do
    let path ← preferencesPath
    -- ~/.config may not exist yet on a fresh Linux account.
    if !onMac then
      if let some folder := (System.FilePath.mk path).parent then IO.FS.createDirAll folder
    writeFileFor .preferences false enabled path bytes

def changePreferences (p : Preferences) : IO Unit := do
  preferences.set p
  storePreferences p.saveFile p

def setSavePreferences (enabled : Bool) : IO Unit := do
  let old ← preferences.get
  let next := {old with saveFile:=enabled}
  try storePreferences (old.saveFile || enabled) next
  finally preferences.set next

def loadPreferences : IO (Option String) := do
  try
    let some bytes ← readFileNative (← preferencesPath) 4096 true | return none
    match decodePreferences bytes with
    | .ok p => preferences.set p; return none
    | .error message => return some message
  catch _ => return some "Preferences could not be loaded; defaults are being used."

structure Document where
  path : String := ""
  text : String := ""
  original : Option ByteArray := none
  newline : String := "\n"
  bom : Bool := false
  deriving Inhabited

def readOptional (path : String) : IO (Option ByteArray) := do
  readFileNative path maxFileBytes.toUSize (← localMode.get)

def canonical (path : String) : IO String := do
  let p ← tk #["file","normalize",path]
  if ← (System.FilePath.mk p).pathExists then return (← IO.FS.realPath p).toString
  let parent := (System.FilePath.mk p).parent.getD "."
  return ((← IO.FS.realPath parent) / (System.FilePath.mk p).fileName.getD "untitled.txt").toString

def decodeDocumentData (path : String) (raw : Option ByteArray) : Except String Document := do
  match raw with
  | none => return {path}
  | some bytes =>
    let bom := bytes.size ≥ 3 && bytes[0]! == 239 && bytes[1]! == 187 && bytes[2]! == 191
    let content := if bom then bytes.extract 3 bytes.size else bytes
    let some value := String.fromUTF8? content | throw "This file is not valid UTF-8. Nothing was changed."
    let rest := value.dropWhile (fun c => c != '\r' && c != '\n')
    let newline := if rest.startsWith "\r\n" then "\r\n" else if rest.startsWith '\r' then "\r" else "\n"
    return {path,original:=raw,bom,newline,text:=value.replace "\r\n" "\n" |>.replace "\r" "\n"}

-- The IO loader uses exactly the pure decoder checked by the proof module.
def decodeDocument (path : String) (raw : Option ByteArray) : IO Document :=
  match decodeDocumentData path raw with
  | .ok doc => pure doc
  | .error message => throw <| IO.userError message

def openDocument (path : String) : IO Document := do
  let path ← canonical path
  let doc ← decodeDocument path (← readOptional path)
  withBudget doc.text.utf8ByteSize maxTextBytes (pure doc)

def encodeDocument (doc : Document) (text : String) : ByteArray :=
  if text == doc.text then doc.original.getD text.toUTF8
  else ((if doc.bom then "\uFEFF" else "") ++ text.replace "\n" doc.newline).toUTF8

-- A successful save is lossless for text and returns the exact reloadable document.
-- In particular, literal leading BOMs and CR text must not silently disappear.
def prepareSave (doc : Document) (text path : String) : Except String (ByteArray × Document) :=
  let bytes := encodeDocument doc text
  match decodeDocumentData path (some bytes) with
  | .error message => .error message
  | .ok saved =>
    if saved.text = text then .ok (bytes, saved)
    else .error "Saving would change the text when reopened (a leading BOM or carriage return). Nothing was written."

def commitPreparedSave (writer : String → ByteArray → IO Unit) (path : String)
    (prepared : ByteArray × Document) : IO Document := do
  writer path prepared.1
  return prepared.2

def saveLosslessWith (writer : String → ByteArray → IO Unit) (doc : Document)
    (text path : String) : IO Document :=
  match prepareSave doc text path with
  | .error message => throw <| IO.userError message
  | .ok prepared => commitPreparedSave writer path prepared

def saveCheckedBody (doc : Document) (text path : String)
    (existing : Option ByteArray) (overwrite : Bool) : IO Document :=
  if !overwrite && existing != (if path == doc.path then doc.original else none) then
    throw <| IO.userError "CONFLICT: file changed on disk or destination already exists."
  else do
    withBudget text.utf8ByteSize maxTextBytes (pure ())
    saveLosslessWith atomicWrite doc text path

def saveDocument (doc : Document) (text path : String) (overwrite := false) : IO Document := do
  let path ← canonical path
  let existing ← readOptional path
  saveCheckedBody doc text path existing overwrite

def delimiter (text : String) (offset : Nat) : Option Nat := Id.run do
  let a := text.toList.toArray
  if offset ≥ a.size then return none
  let c := a[offset]!
  if ['"','\'','`','/','\\'].contains c then
    -- An odd number of the same quote before it means this one closes a string (#28).
    let before := ((List.range offset).filter (fun i => a[i]! == c)).length
    if before % 2 == 1 then
      for i in (List.range offset).reverse do
        if a[i]! == c then return some i
      return none
    for i in [offset+1:a.size] do
      if a[i]! == c then return some i
    return none
  let pairs := [('(',')'),('[',']'),('{','}'),('<','>')]
  let pair := pairs.find? (fun p => p.1 == c || p.2 == c)
  let some (left,right) := pair | return none
  let forward := c == left
  let other := if forward then right else left
  let indices := if forward then (List.range (a.size-offset-1)).map (·+offset+1) else (List.range offset).reverse
  let mut depth := 1
  for i in indices do
    if a[i]! == c then depth := depth+1
    if a[i]! == other then
      depth := depth-1
      if depth == 0 then return some i
  return none

-- Total list operations replace the index-based loops. The classifier remains
-- the same Unicode-aware C primitive; the bounds hold for any classifier.
def wordBoundaryBy (isWord : Char → Bool) (text : String) (offset : Nat)
    (forward : Bool) : Nat :=
  let chars := text.toList
  let start := min offset chars.length
  if forward then
    chars.length - (((chars.drop start).dropWhile isWord).dropWhile (fun c => !isWord c)).length
  else
    (((chars.take start).reverse.dropWhile (fun c => !isWord c)).dropWhile isWord).length

def wordBoundary (text : String) (offset : Nat) (forward := false) : Nat :=
  wordBoundaryBy (fun c => isWordChar c.val) text offset forward

def indentLine (line : String) (amount : Int) : String :=
  if amount == 0 then line
  else if amount > 0 then spaces amount.toNat ++ line
  else if line.startsWith '\t' then charSlice line 1 line.length
  else charSlice line (min amount.natAbs (line.toList.takeWhile (· == ' ')).length) line.length

def indentText (s : String) (amount : Int) : String :=
  join <| ((s.split '\n').toList.map (·.copy)).map (fun line => indentLine line amount)

def fillText (s : String) : String := Id.run do
  let indent := leading s
  let paragraphs := s.splitOn "\n\n"
  let mut output := []
  for p in paragraphs do
    let ws := (p.splitOn "\n" |>.flatMap (·.splitOn " ") |>.flatMap (·.splitOn "\t")).filter (· != "")
    let mut lines := []
    let mut current := indent
    for word in ws do
      if current != indent && current.length+word.length+1 > 80 then
        lines := lines ++ [current]; current := indent
      current := current ++ (if current == indent then "" else " ") ++ word
    lines := lines ++ [current]
    output := output ++ [join lines]
  return join output "\n\n"

abbrev RunningChild := IO.Process.Child {stdin:=.null,stdout:=.piped,stderr:=.piped}
structure ShellJob where
  child : RunningChild
  task : Task (Except IO.Error IO.Process.Output)
  before : String
  ranges : Array (String × String)
  filter : Bool
  inline : Bool

structure Window where
  id : String
  pane : String
  panes : Array String
  doc : Document := {}
  seen : Option ByteArray := none
  unavailable : Bool := false
  font : Nat := 13
  overtype : Bool := false
  anchor : String := ""
  query : String := ""
  replacement : String := ""
  incrementalOrigin : String := "1.0"
  recording : Bool := false
  replaying : Bool := false
  recorded : Array (Array String) := #[]
  lastAction : Array String := #[]
  repeatLeft : Nat := 0
  busy : Bool := false
  job : Option ShellJob := none
  /-- Name shown for a window that is not a file yet, e.g. "Keyboard Shortcuts". -/
  title : String := ""
  /-- Rows and columns of a rectangular selection, so short rows still count (#25). -/
  rectangle : Option (Nat × Nat × Nat × Nat) := none
  /-- Size and modification time of the file at the last check (#41). -/
  stamp : String := ""
  deriving Inhabited

initialize windows : IO.Ref (Array Window) ← IO.mkRef #[]
initialize serial : IO.Ref Nat ← IO.mkRef 0
initialize previous : IO.Ref String ← IO.mkRef ""
initialize active : IO.Ref String ← IO.mkRef ""
def getWindow (id : String) : IO Window := do
  let some w := (← windows.get).find? (·.id == id) | throw <| IO.userError "Window was closed."
  return w
def change (id : String) (f : Window → Window) : IO Unit := windows.modify (·.map (fun w => if w.id == id then f w else w))
def widgetExists (path : String) : IO Bool := return truth (← tk #["winfo","exists",path])
def textCall (id : String) (args : Array String) : IO String := do tk (#[ (← getWindow id).pane ] ++ args)
def textCmd (id : String) (args : Array String) : IO Unit := do discard <| textCall id args
def contents (id : String) : IO String := textCall id #["get","1.0","end-1c"]
def dirty (id : String) : IO Bool := return (← contents id) != (← getWindow id).doc.text
def actionScript (id : String) (args : Array String) : IO String := tk (#["list","editor",id] ++ args)
def bindAction (widget key id : String) (args : Array String) (stop := true) : IO Unit := do
  cmd #["bind",widget,key,(← actionScript id args) ++ if stop then "; break" else ""]
def feedback (id msg : String) : IO Unit := cmd #["set",id++"_feedback",msg]
-- Bring the window a dialog is about to the front first: the dialog is transient for
-- it, so it could otherwise open behind another LeanEdit window (seen on Linux).
def raiseWindow (id : String) : IO Unit := do
  if ← widgetExists id then cmd #["wm","deiconify",id]; cmd #["raise",id]
-- On Windows, after a dialog (the message box below, ask, choose) had closed, the keyboard
-- did not come back to the text: typing and shortcuts did nothing until a click in the text.
-- Give it back to the widget that had it before the dialog, if that still exists, else to
-- the window's text; not while another dialog holds the grab. Read `before` before
-- raiseWindow: on Windows its `wm deiconify` can move the keyboard to the window itself.
-- Linux and macOS are left as they are; the GUI self-test sets windowsOnly := false.
def returnKeyboard (id before : String) (windowsOnly := true) : IO Unit := do
  if windowsOnly && !onWindows then return
  try
    if !(← widgetExists id) then return
    if (← tk #["grab","current",id]) != "" then return
    let keep := before != "" && before != id && truth (← tk #["winfo","exists",before])
    let text := (← getWindow id).pane
    cmd #["focus","-force",if keep then before else text]
  catch _ => pure ()
def message (id title body : String) (kind := "ok") : IO String := do
  let before ← tk #["focus"]
  raiseWindow id
  let answer ← tk #["tk_messageBox","-parent",id,"-title",title,"-message",body,"-type",kind]
  returnKeyboard id before
  return answer
def alert (id title body : String) : IO Unit := do discard <| message id title body
-- The file format the status bar shows (LIN-5): encoding, BOM and the line ending kept on save.
def formatLabel (doc : Document) : String :=
  "UTF-8" ++ (if doc.bom then " with BOM" else "") ++ "    |    " ++
    (if doc.newline == "\r\n" then "CRLF" else if doc.newline == "\r" then "CR" else "LF")
/-- Window title and Window-menu name: the file, else the window's own label. -/
def displayName (w : Window) (untitled := "Untitled") : String :=
  if w.doc.path != "" then w.doc.path else if w.title != "" then w.title else untitled
def updateStatus (id : String) : IO Unit := do
  let w ← getWindow id
  let name := displayName w
  cmd #["wm","title",id,(if ← dirty id then "* " else "") ++ name ++ " — LeanEdit"]
  let index := (← textCall id #["index","insert"]).splitOn "."
  let mode := if w.recording then "Recording" else if w.overtype then "Overtype" else "Insert"
  cmd #[id++".status","configure","-text",s!"Line {index[0]!}, Column {number index[1]!+1}    |    {mode}    |    {formatLabel w.doc}    |    {if ← localMode.get then "Local mode" else "Exports allowed"}    |    {name}"]

def ranges (id : String) : IO (Array (String × String)) := do
  let mut values ← words (← textCall id #["tag","ranges","rectsel"])
  if values.isEmpty then values ← words (← textCall id #["tag","ranges","sel"])
  return ((List.range (values.size/2)).map fun i => (values[2*i]!,values[2*i+1]!)).toArray
def selected (id : String) : IO String := do
  let mut result := []
  let rectangle := (← getWindow id).rectangle
  if let some (top,bottom,left,right) := rectangle then
    if (← textCall id #["tag","ranges","rectsel"]) != "" then
      -- Every row of the rectangle, also those too short to reach it (#25).
      for row in [top:bottom+1] do
        result := result ++ [← textCall id #["get",s!"{row}.{left}",s!"{row}.{right}"]]
      return join result
  for (a,b) in ← ranges id do result := result ++ [← textCall id #["get",a,b]]
  return join result
def deselect (id : String) : IO Unit := do
  for tag in #["sel","rectsel"] do textCmd id #["tag","remove",tag,"1.0","end"]
  change id fun w => {w with anchor:="",rectangle:=none}
/-- Text from the clipboard, shell output or a shortcut uses LF line endings in the
    editor, as an opened file does: a carriage return could not be saved (#37). -/
def plainNewlines (value : String) : String := value.replace "\r\n" "\n" |>.replace "\r" "\n"

def insertText (id value : String) : IO Unit := do
  let value := plainNewlines value
  let rs ← ranges id
  let rectangular := (← textCall id #["tag","ranges","rectsel"]) != ""
  let mut removed := 0
  for (first,last) in rs do removed := removed + (← textCall id #["get",first,last]).utf8ByteSize
  let copies := if rectangular then rs.size else 1
  withBudget ((← contents id).utf8ByteSize - removed + copies * value.utf8ByteSize) maxTextBytes (pure ())
  textCmd id #["edit","separator"]
  if rectangular then
    for (a,b) in rs.reverse do textCmd id #["replace",a,b,value]
  else
    if !rs.isEmpty then
      textCmd id #["mark","set","insert",rs[0]!.1]
      textCmd id #["delete",rs[0]!.1,rs[0]!.2]
    else if (← getWindow id).overtype && !(value.contains '\n') then
      let finish ← textCall id #["index",s!"insert+{value.length}c"]
      let finish ← if truth (← textCall id #["compare",finish,">","insert lineend"]) then textCall id #["index","insert lineend"] else pure finish
      textCmd id #["delete","insert",finish]
    textCmd id #["insert","insert",value]
  deselect id
  textCmd id #["see","insert"]

-- The bar checkExternal shows above the text when the file changes on disk (WIN-2).
def clearNotice (id : String) : IO Unit := do
  if ← widgetExists (id++".notice") then cmd #["destroy",id++".notice"]

/-- The Tk text widget ends a string at a NUL character, so a document with one
    would show (and later save) only the text before it (#16). -/
def ensureShowable (doc : Document) : IO Unit :=
  if doc.text.contains '\u0000' then
    throw <| IO.userError "This file contains a NUL character (code 0). LeanEdit cannot show the text after it, so the file was not opened and nothing was changed."
  else pure ()

def install (id : String) (doc : Document) : IO Unit := do
  ensureShowable doc
  clearNotice id
  change id fun w => {w with doc,seen:=doc.original,unavailable:=false,stamp:=""}
  textCmd id #["delete","1.0","end"]
  textCmd id #["insert","1.0",doc.text]
  textCmd id #["edit","reset"]
  textCmd id #["edit","modified","0"]
  deselect id
  for mark in ← words (← textCall id #["mark","names"]) do
    if mark.startsWith "bookmark_" then textCmd id #["mark","unset",mark]
  textCmd id #["mark","set","insert","1.0"]
  cmd #["focus",(← getWindow id).pane]
  updateStatus id

def ask (id title prompt initial : String) : IO (Option String) := do
  let before ← tk #["focus"]
  let dialog := id++".prompt"
  if ← widgetExists dialog then cmd #["destroy",dialog]
  cmd #["toplevel",dialog]; cmd #["wm","title",dialog,title]; cmd #["wm","transient",dialog,id]
  cmd #["label",dialog++".label","-text",prompt]; cmd #["pack",dialog++".label","-padx","20","-pady","10"]
  cmd #["entry",dialog++".entry","-width","50","-exportselection","0","-validate","key","-validatecommand","::leanedit::entryAllowed %P"]
  cmd #[dialog++".entry","insert","0",initial]; cmd #[dialog++".entry","selection","range","0","end"]
  cmd #["pack",dialog++".entry","-padx","20","-pady","8"]
  cmd #["set",id++"_answer",""]; cmd #["set",id++"_accepted","0"]
  let accept := s!"set {id}_answer [{dialog}.entry get]; set {id}_accepted 1; destroy {dialog}"
  cmd #["button",dialog++".ok","-text","OK","-command",accept]; cmd #["pack",dialog++".ok","-pady","8"]
  cmd #["bind",dialog,"<Return>",accept]; cmd #["bind",dialog,"<Escape>","destroy "++dialog]
  raiseWindow id; cmd #["::tk::PlaceWindow",dialog,"widget",id]
  cmd #["grab","set",dialog]; cmd #["focus",dialog++".entry"]; cmd #["tkwait","window",dialog]
  returnKeyboard id before
  if truth (← tk #["set",id++"_accepted"]) then return some (← tk #["set",id++"_answer"])
  return none

-- A question with its own buttons; returns the chosen value, or "" for Escape or closing.
-- Built like ask: transient for, raised with and centred on the window it is about.
def choose (id title body : String) (buttons : List (String × String)) : IO String := do
  let before ← tk #["focus"]
  let dialog := id++".choice"
  if ← widgetExists dialog then cmd #["destroy",dialog]
  cmd #["toplevel",dialog]; cmd #["wm","title",dialog,title]; cmd #["wm","transient",dialog,id]
  cmd #["label",dialog++".label","-text",body,"-wraplength","440","-justify","left"]
  cmd #["pack",dialog++".label","-padx","20","-pady","12"]
  cmd #["frame",dialog++".buttons"]; cmd #["pack",dialog++".buttons","-padx","12","-pady","10"]
  cmd #["set",id++"_choice",""]
  for ((label,value),index) in buttons.zipIdx do
    let button := dialog++s!".buttons.b{index}"
    cmd #["button",button,"-text",label,"-command",s!"set {id}_choice {value}; destroy {dialog}"]
    cmd #["pack",button,"-side","left","-padx","4"]
  cmd #["bind",dialog,"<Escape>","destroy "++dialog]
  raiseWindow id; cmd #["::tk::PlaceWindow",dialog,"widget",id]
  -- The last button is Cancel: the safe choice has the focus.
  cmd #["grab","set",dialog]; cmd #["focus",dialog++s!".buttons.b{buttons.length-1}"]
  cmd #["tkwait","window",dialog]
  returnKeyboard id before
  tk #["set",id++"_choice"]

/-- Which save conflict applies (LIN-4), from what Save compares: the destination after
    resolving links, the document's own file, its recorded original and what is there now. -/
def conflictKind (docPath resolved : String) (original existing : Option ByteArray) : String :=
  if resolved != docPath then "exists"
  else match original, existing with
    | some _, none => "deleted"
    | none, some _ => "created"
    | _, _ => "changed"

def save (id : String) (saveAs := false) : IO Bool := do
  let w ← getWindow id
  let mut path := w.doc.path
  if saveAs || path == "" then
    path ← tk #["tk_getSaveFile","-parent",id,"-initialfile",if path == "" then "untitled.txt" else (System.FilePath.mk path).fileName.getD "untitled.txt","-confirmoverwrite","0"]
  if path == "" then return false
  let text ← contents id
  let doc ← try saveDocument w.doc text path
    catch e =>
      if (toString e).contains 'C' && (toString e).startsWith "CONFLICT:" then
        -- Say which case applies, and offer Save As and Reload besides Overwrite.
        let resolved ← try canonical path catch _ => pure path
        let existing ← try readOptional resolved catch _ => pure (some ByteArray.empty)
        let name := (System.FilePath.mk resolved).fileName.getD resolved
        let keep := "\n\nOverwrite replaces it with your version. Save As… keeps both."
        let (title,body,buttons) := match conflictKind w.doc.path resolved w.doc.original existing with
          | "exists" => ("File already exists", s!"{name} already exists in that folder.\n\nReplace overwrites it with this document.",
              [("Replace","overwrite"),("Choose Another Name…","saveas"),("Cancel","cancel")])
          | "deleted" => ("File deleted on disk", s!"{name} was deleted or moved by another program since you opened it.\n\nOverwrite saves your version there again. Save As… saves it somewhere else.",
              [("Overwrite","overwrite"),("Save As…","saveas"),("Cancel","cancel")])
          | "created" => ("File created on disk", s!"A file named {name} was created by another program since you started this document."++keep++" Reload shows that file instead (your unsaved text is lost).",
              [("Overwrite","overwrite"),("Save As…","saveas"),("Reload","reload"),("Cancel","cancel")])
          | _ => ("File changed on disk", s!"{name} was changed by another program since you opened or last saved it."++keep++" Reload shows the version on disk instead (your unsaved changes are lost).",
              [("Overwrite","overwrite"),("Save As…","saveas"),("Reload","reload"),("Cancel","cancel")])
        match ← choose id title body buttons with
        | "overwrite" => saveDocument w.doc text path true
        -- Queued, not called: save would otherwise have to call itself.
        | "saveas" => cmd #["after","idle",← actionScript id #["save","1"]]; return false
        | "reload" => cmd #["after","idle",← actionScript id #["revert"]]; return false
        | _ => return false
      else throw e
  change id fun current => {current with doc,seen:=doc.original,unavailable:=false,stamp:=""}
  clearNotice id
  updateStatus id
  return true

-- The name the Window menu shows, without the folder: "hello.txt" or "Untitled 2".
def documentName (w : Window) : String :=
  if w.doc.path == "" then displayName w ("Untitled "++(w.id.drop 2).toString)
  else (System.FilePath.mk w.doc.path).fileName.getD w.doc.path

def confirmDiscard (id : String) : IO Bool := do
  if !(← dirty id) then return true
  let name := documentName (← getWindow id)
  match ← message id "Unsaved changes" s!"Save changes to {name}?\n\nYes saves them, No discards them, Cancel keeps the window open." "yesnocancel" with
  | "yes" => save id
  | "no" => return true
  | _ => return false

def reload (id : String) (manual := true) : IO Unit := do
  let w ← getWindow id
  if w.doc.path == "" then return
  -- Ask only when there is something to lose: (← …) inside && would always ask (#20).
  if manual && (← dirty id) then
    if (← message id "Revert" "Discard unsaved changes and reload?" "yesno") != "yes" then return
  let doc ← openDocument w.doc.path
  if doc.original.isNone then throw <| IO.userError "File no longer exists. Your open text has been kept."
  let cursor ← textCall id #["index","insert"]
  let scroll ← words (← textCall id #["yview"])
  install id doc
  textCmd id #["mark","set","insert",cursor]
  textCmd id #["yview","moveto",scroll[0]!]

def focusPane (id pane : String) : IO Unit := do
  if !(← getWindow id).panes.contains pane then return
  if (← active.get) != id then previous.set (← active.get); active.set id
  change id fun w => {w with pane}
  cmd #[id++".frame.v","configure","-command",← tk #["list",pane,"yview"]]
  cmd #[id++".frame.h","configure","-command",← tk #["list",pane,"xview"]]
  cmd #[pane,"configure","-yscrollcommand",id++".frame.v set","-xscrollcommand",id++".frame.h set"]

def activateWindow (id : String) : IO Unit := do
  let w ← getWindow id
  -- Respect modal dialogs: do not steal focus from a current grab.
  if (← tk #["grab","current",id]) != "" then return
  cmd #["wm","deiconify",id]
  cmd #["raise",id]
  focusPane id w.pane
  cmd #["focus","-force",w.pane]

def clipboardRoute {α : Type} (localOnly : Bool) (privateAction systemAction : IO α) : IO α :=
  if localOnly then privateAction else systemAction

def getClipboardWithMode (localOnly : Bool) : IO String :=
  clipboardRoute localOnly privateClipboard.get (selectionGet #["clipboard","get"])

def getClipboard : IO String := do getClipboardWithMode (← localMode.get)

def setClipboardWithMode (localOnly : Bool) (value : String) : IO Unit :=
  withBudget value.utf8ByteSize maxTextBytes <|
    clipboardRoute localOnly (privateClipboard.set value) (do
      exportUsed.set true
      cmd #["clipboard","clear"]; cmd #["clipboard","append","--",value])

def copyOrCutWithMode (localOnly : Bool) (value : String) (cut : Bool)
    (deleteSelection : IO Unit) : IO Unit := do
  setClipboardWithMode localOnly value
  if cut then deleteSelection

-- Tcl class bindings for editor/dialog controls use the same in-process buffer.
@[export editor_private_clipboard] def privateClipboardCall (op value : String) : IO String := do
  if op == "get" then return ← privateClipboard.get
  if op == "clear" then privateClipboard.set ""; return ""
  if op == "append" then
    let old ← privateClipboard.get
    withBudget (old.utf8ByteSize + value.utf8ByteSize) maxTextBytes (pure ())
    privateClipboard.set (old ++ value)
    return ""
  throw <| IO.userError "Unsupported private clipboard operation."

def clipboard (id op : String) : IO Unit := do
  if op == "paste" then insertText id (← getClipboard)
  else
    let value ← selected id
    if value != "" then
      copyOrCutWithMode (← localMode.get) value (op == "cut") (insertText id "")

def pasteColumn (id value : String) : IO Unit := do
  let value := plainNewlines value
  let rc := (← textCall id #["index","insert"]).splitOn "."
  let row := number rc[0]!
  let col := number rc[1]!
  withBudget ((← contents id).utf8ByteSize + value.utf8ByteSize + (col+1) * (value.splitOn "\n").length) maxTextBytes (pure ())
  textCmd id #["edit","separator"]
  for (line,offset) in (value.splitOn "\n").zipIdx do
    let target := row+offset
    while number ((← textCall id #["index","end-1c"]).splitOn ".")[0]! < target do textCmd id #["insert","end-1c","\n"]
    let len := number ((← textCall id #["index",s!"{target}.end"]).splitOn ".")[1]!
    if len < col then textCmd id #["insert",s!"{target}.end",spaces (col-len)]
    textCmd id #["insert",s!"{target}.{col}",line]
  textCmd id #["edit","separator"]

def selectTo (id target : String) (rect := false) : IO Unit := do
  let w ← getWindow id
  let anchor ← if w.anchor == "" then textCall id #["index","insert"] else pure w.anchor
  deselect id
  change id fun current => {current with anchor}
  if rect then
    let a := anchor.splitOn "."; let b := target.splitOn "."
    withBudget (max (number a[0]!) (number b[0]!) - min (number a[0]!) (number b[0]!) + 1) maxMatches (pure ())
    for row in [min (number a[0]!) (number b[0]!):max (number a[0]!) (number b[0]!)+1] do
      textCmd id #["tag","add","rectsel",s!"{row}.{min (number a[1]!) (number b[1]!)}",s!"{row}.{max (number a[1]!) (number b[1]!)}"]
    change id fun current => {current with rectangle:=some (min (number a[0]!) (number b[0]!),
      max (number a[0]!) (number b[0]!),min (number a[1]!) (number b[1]!),max (number a[1]!) (number b[1]!))}
  else
    let forwards := truth (← textCall id #["compare",anchor,"<",target])
    textCmd id #["tag","add","sel",if forwards then anchor else target,if forwards then target else anchor]
  textCmd id #["mark","set","insert",target]; textCmd id #["see",target]

def search (id : String) (backwards := false) : IO Unit := do
  let w ← getWindow id
  let q ← if ← widgetExists (id++".find") then tk #["set",id++"_query"] else pure w.query
  let r ← if ← widgetExists (id++".find") then tk #["set",id++"_replacement"] else pure w.replacement
  change id fun c => {c with query:=q,replacement:=r}
  if q == "" then feedback id "Enter text to find."; return
  let rs ← ranges id
  let origin := if backwards && !rs.isEmpty then rs[0]!.1 else "insert"
  let args := #["search","-exact","-count",id++"_length"] ++ (if backwards then #["-backwards"] else #[]) ++ #["--",q]
  let mut first ← textCall id (args ++ #[origin,if backwards then "1.0" else "end"])
  if first == "" then first ← textCall id (args ++ #[if backwards then "end-1c" else "1.0",origin])
  if first == "" then feedback id "No match found (case sensitive)."; cmd #["bell"]; return
  let count ← tk #["set",id++"_length"]
  let last ← textCall id #["index",first++"+"++count++"c"]
  deselect id
  textCmd id #["tag","add","sel",first,last]
  textCmd id #["mark","set","insert",last]; textCmd id #["see",first]
  let rc := first.splitOn "."
  feedback id s!"Found at line {rc[0]!}, column {number rc[1]!+1}."

def findDialog (id : String) (backwards := false) (replaceMode := false) : IO Unit := do
  let w ← getWindow id
  let p := id++".find"
  if ← widgetExists p then cmd #["destroy",p]
  cmd #["toplevel",p]; cmd #["wm","title",p,"Find / Replace"]; cmd #["wm","transient",p,id]
  cmd #["wm","protocol",p,"WM_DELETE_WINDOW",← actionScript id #["closefind"]]
  cmd #["set",id++"_query",w.query]; cmd #["set",id++"_replacement",w.replacement]; feedback id ""
  for (name,caption,varName,row) in [("query","Find (case sensitive)","_query","0"),("replacement","Replace with","_replacement","1")] do
    cmd #["label",p++".l"++name,"-text",caption]; cmd #["grid",p++".l"++name,"-row",row,"-column","0","-padx","8","-pady","6"]
    cmd #["entry",p++"."++name,"-width","35","-textvariable",id++varName,"-exportselection","0","-validate","key","-validatecommand","::leanedit::entryAllowed %P"]
    cmd #["grid",p++"."++name,"-row",row,"-column","1","-padx","8","-pady","6"]
  cmd #["frame",p++".buttons"]; cmd #["grid",p++".buttons","-row","2","-columnspan","2","-pady","8"]
  for (key,caption,action) in [("next","Find Next","find"),("replace","Replace","replace"),("all","Replace All","replaceall"),("close","Close","closefind")] do
    cmd #["button",p++".buttons."++key,"-text",caption,"-command",← actionScript id #[action,if backwards then "1" else "0"]]
    cmd #["pack",p++".buttons."++key,"-side","left","-padx","4"]
  cmd #["label",p++".feedback","-textvariable",id++"_feedback","-anchor","w"]
  cmd #["grid",p++".feedback","-row","3","-columnspan","2","-sticky","ew","-padx","8","-pady","6"]
  bindAction p "<Return>" id #[if replaceMode then "replace" else "find",if backwards then "1" else "0"]
  bindAction p "<Escape>" id #["closefind"]
  for modifier in shortcutModifiers do
    bindAction p s!"<{modifier}-w>" id #["closefind"]
    bindAction p s!"<{modifier}-g>" id #["find","0"]
    bindAction p s!"<{modifier}-Shift-G>" id #["find","1"]
  cmd #[p++".query","selection","range","0","end"]
  cmd #["after","idle",← tk #["list","focus",p++".query"]]

def replaceMatches (id : String) (all := false) (backwards := false) : IO Unit := do
  if ← widgetExists (id++".find") then
    let q ← tk #["set",id++"_query"]; let r ← tk #["set",id++"_replacement"]
    change id fun w => {w with query:=q,replacement:=r}
  let w ← getWindow id
  if w.query == "" then feedback id "Enter text to find."; return
  let mut hits : Array (String × String) := #[]
  if all then
    let mut cursor := "1.0"
    repeat
      let first ← textCall id #["search","-exact","-count",id++"_length","--",w.query,cursor,"end"]
      if first == "" then break
      let count ← tk #["set",id++"_length"]
      cursor ← textCall id #["index",first++"+"++count++"c"]
      if hits.size + 1 > maxMatches then
        throw <| IO.userError "There are more than 10,000 matches. Replace All handles at most 10,000 at a time, so nothing was replaced. Search for a longer, more specific text, or replace in smaller steps."
      hits := hits.push (first,cursor)
  else if (← selected id) == w.query then hits ← ranges id
  let size := (← contents id).utf8ByteSize
  withBudget (size - hits.size * w.query.utf8ByteSize + hits.size * w.replacement.utf8ByteSize) maxTextBytes (pure ())
  textCmd id #["edit","separator"]; textCmd id #["configure","-autoseparators","0"]
  try for (a,b) in hits.reverse do textCmd id #["replace",a,b,w.replacement]
  finally textCmd id #["configure","-autoseparators","1"]; textCmd id #["edit","separator"]
  if all then feedback id s!"Replaced {hits.size} occurrence(s)." else search id backwards

def moveCursor (id key : String) (control shift rect : Bool) : IO Unit := do
  let cursor ← textCall id #["index","insert"]
  let row := number (cursor.splitOn ".")[0]!
  let mut target := cursor
  if control && (key == "Left" || key == "Right") then
    let offset := (← textCall id #["get","1.0","insert"]).length
    target := s!"1.0+{wordBoundary (← contents id) offset (key == "Right")}c"
  else if control && (key == "Up" || key == "Down") then
    let last := number ((← textCall id #["index","end-1c"]).splitOn ".")[0]!
    let mut next := if key == "Up" then row-1 else row+1
    while next > 1 && next < last && trim (← textCall id #["get",s!"{next}.0",s!"{next}.end"]) != "" do
      next := if key == "Up" then next-1 else next+1
    target := s!"{max 1 (min last next)}.0"
  else if key == "Prior" || key == "Next" then
    let sign := if key == "Prior" then "-" else "+"
    let direction := if key == "Prior" then "-1" else "1"
    if control then
      textCmd id #["xview","scroll",direction,"pages"]
      target := "insert"++sign++"60c"
    else
      let height ← tk #["winfo","height",(← getWindow id).pane]
      let top := number ((← textCall id #["index","@0,0"]).splitOn ".")[0]!
      let bottom := number ((← textCall id #["index","@0,"++height]).splitOn ".")[0]!
      target := "insert"++sign++toString (max 1 (bottom-top-1))++" display lines"
      textCmd id #["yview","scroll",direction,"pages"]
  else
    target := match key with
      | "Left" => "insert-1c" | "Right" => "insert+1c"
      | "Home" => if control then "1.0" else "insert linestart"
      | "End" => if control then "end-1c" else "insert lineend"
      | "Up" => "insert-1 display lines" | "Down" => "insert+1 display lines"
      | _ => cursor
  target ← textCall id #["index",target]
  if truth (← textCall id #["compare",target,">","end-1c"]) then target ← textCall id #["index","end-1c"]
  if shift then selectTo id target rect else
    deselect id; textCmd id #["mark","set","insert",target]; textCmd id #["see",target]

def deleteSpan (id mode : String) : IO Unit := do
  if !(← ranges id).isEmpty then insertText id ""; return
  textCmd id #["edit","separator"]
  match mode with
  | "back" => textCmd id #["delete","insert-1c","insert"]
  | "forward" => textCmd id #["delete","insert","insert+1c"]
  | "start" => textCmd id #["delete","insert linestart","insert"]
  | "end" => textCmd id #["delete","insert","insert lineend"]
  | "word" =>
    let offset := (← textCall id #["get","1.0","insert"]).length
    textCmd id #["delete",s!"1.0+{wordBoundary (← contents id) offset}c","insert"]
  | _ => pure ()

def transform (id action : String) (arg := "") : IO Unit := do
  let rs ← ranges id
  if action == "change_case" then
    let rs ← if rs.isEmpty then pure #[(← textCall id #["index","insert"],← textCall id #["index","insert+1c"])] else pure rs
    let mut replacements : Array (String × String × String) := #[]
    let mut size := (← contents id).utf8ByteSize
    for (first,last) in rs.reverse do
      let value ← textCall id #["get",first,last]
      let replacement ← tk #["string",if truth arg then "tolower" else "toupper",value]
      size := size - value.utf8ByteSize + replacement.utf8ByteSize
      withBudget size maxTextBytes (pure ())
      replacements := replacements.push (first,last,replacement)
    textCmd id #["edit","separator"]
    for (first,last,replacement) in replacements do textCmd id #["replace",first,last,replacement]
    textCmd id #["edit","separator"]
    return
  let mut first := if rs.isEmpty then "insert linestart" else rs[0]!.1
  let mut last := if rs.isEmpty then "insert lineend" else rs[rs.size-1]!.2
  if action == "shift_indent" then
    first ← textCall id #["index",first++" linestart"]
    if !rs.isEmpty && (last.splitOn ".")[1]! == "0" then last ← textCall id #["index",last++"-1c"]
    last ← textCall id #["index",last++" lineend"]
  if action == "fill_paragraph" && !rs.isEmpty && (last.splitOn ".")[1]! == "0" &&
      truth (← textCall id #["compare",first,"<",last]) then
    -- A whole-line selection ends at the start of the next line; keep that line break (#19).
    last ← textCall id #["index",last++"-1c"]
  if action == "fill_paragraph" && rs.isEmpty then
    let lines := (← contents id).splitOn "\n" |>.toArray
    let mut row := number ((← textCall id #["index","insert"]).splitOn ".")[0]! - 1
    let mut endRow := row
    while row > 0 && trim lines[row-1]! != "" do row := row-1
    while endRow+1 < lines.size && trim lines[endRow+1]! != "" do endRow := endRow+1
    first := s!"{row+1}.0"; last := s!"{endRow+1}.end"
  let value ← textCall id #["get",first,last]
  if action == "shift_indent" then
    let extra := (arg.toInt?.getD 4).toNat * (value.splitOn "\n").length
    withBudget (value.utf8ByteSize + extra) maxTextBytes (pure ())
  if action == "fill_paragraph" then
    withBudget (value.utf8ByteSize + (leading value).utf8ByteSize * (value.length + 1)) maxTextBytes (pure ())
  let replacement := if action == "shift_indent" then indentText value (arg.toInt?.getD 4)
    else if action == "change_case" then if truth arg then value.toLower else value.toUpper
    else fillText value
  textCmd id #["edit","separator"]; textCmd id #["replace",first,last,replacement]; textCmd id #["edit","separator"]
  -- Keep the shifted lines selected, so the next Shift moves the same block (#47).
  if action == "shift_indent" && !rs.isEmpty then
    deselect id
    textCmd id #["tag","add","sel",first,s!"{first}+{replacement.length}c"]

def matchBracket (id : String) (extend : Bool) : IO Unit := do
  let text ← contents id
  let offset := (← textCall id #["get","1.0","insert"]).length
  let found := (delimiter text offset).orElse (fun _ => if offset > 0 then delimiter text (offset-1) else none)
  if let some index := found then
    let target ← textCall id #["index",s!"1.0+{index}c"]
    if extend then selectTo id target else deselect id; textCmd id #["mark","set","insert",target]
    textCmd id #["see",target]
  else cmd #["bell"]

def bookmark (id : String) (go extend : Bool) : IO Unit := do
  let some value ← ask id (if go then "Go to Mark" else "Set Mark") "Mark name (a–z)" "a" | return
  let name := trim value |>.toLower
  if name.length != 1 || !(name.toList.all fun c => c >= 'a' && c <= 'z') then return
  let mark := "bookmark_"++name
  if go then
    if !(← words (← textCall id #["mark","names"])).contains mark then alert id "Mark" "That mark is not set."; return
    let target ← textCall id #["index",mark]
    if extend then selectTo id target else deselect id; textCmd id #["mark","set","insert",target]
    textCmd id #["see",target]
  else textCmd id #["mark","set",mark,"insert"]

/-- Stop a shell command and everything it started. Shell commands run in their
    own session (setsid), so on Linux the bridge kills that whole process group:
    Child.kill signals only the shell, and a command it did not exec (Debian's
    dash keeps `yes x` as a grandchild) would survive, keep the output pipes open
    and block the readers. On Windows the bridge ends the command's process tree.
    macOS keeps Child.kill. -/
def stopShell (child : RunningChild) : IO Unit :=
  if onMac then child.kill else killTree child.pid

def cancelOperation (id : String) : IO Unit := do
  let w ← getWindow id
  if let some job := w.job then try stopShell job.child catch _ => pure ()
  change id fun c => {c with recording:=false,replaying:=false,repeatLeft:=0,job:=none}
  deselect id

-- The stream accumulator carries its bound in its type; the proof is erased
-- from native code. An oversized chunk is rejected before concatenation.
structure BoundedBytes (limit : Nat) where
  data : ByteArray
  within : data.size ≤ limit

def appendBounded {limit : Nat} (buffer : BoundedBytes limit) (chunk : ByteArray) :
    Except String (BoundedBytes limit) :=
  if h : buffer.data.size + chunk.size ≤ limit then
    .ok ⟨buffer.data ++ chunk, by simpa only [ByteArray.size_append] using h⟩
  else .error "Shell output exceeded 1 MiB; command stopped."

def readStreamBounded (stream : IO.FS.Stream) (child : RunningChild) : IO String := do
  let mut bytes : BoundedBytes maxShellBytes := ⟨ByteArray.empty, by simp⟩
  repeat
    let chunk ← stream.read 4096
    if chunk.isEmpty then break
    match appendBounded bytes chunk with
    | .error message =>
      try stopShell child catch _ => pure ()
      throw <| IO.userError message
    | .ok next => bytes := next
  let some text := String.fromUTF8? bytes.data | throw <| IO.userError "Shell output is not UTF-8."
  return text

def launchShellWithMode (localOnly : Bool) (command input : String)
    (cwd : Option System.FilePath := none) : IO (RunningChild × Task (Except IO.Error IO.Process.Output)) :=
  withExport localOnly do
    withBudget command.utf8ByteSize 65536 (pure ())
    withBudget input.utf8ByteSize maxTextBytes (pure ())
    exportUsed.set true
    let spawnArgs : IO.Process.SpawnArgs := {
      cmd:="/bin/sh",args:=#["-c",command], cwd:=cwd,
      stdin:=.piped,stdout:=.piped,stderr:=.piped,setsid:=true}
    let (stdin,child) ← (← IO.Process.spawn spawnArgs).takeStdin
    let writer ← IO.asTask (stdin.putStr input *> stdin.flush) .dedicated
    let task ← IO.asTask (do
      let output ← IO.asTask (readStreamBounded (IO.FS.Stream.ofHandle child.stdout) child) .dedicated
      let errors ← IO.asTask (readStreamBounded (IO.FS.Stream.ofHandle child.stderr) child) .dedicated
      let exitCode ← child.wait
      let stdout ← IO.ofExcept output.get
      let stderr ← IO.ofExcept errors.get
      try IO.ofExcept writer.get catch _ => pure ()
      return {exitCode,stdout,stderr} : IO IO.Process.Output) .dedicated
    return (child,task)

/-- Windows programs end lines with CRLF; the editor keeps LF in memory. -/
def lfOutput (output : IO.Process.Output) : IO.Process.Output :=
  {output with stdout:=output.stdout.replace "\r\n" "\n",stderr:=output.stderr.replace "\r\n" "\n"}

def launchShell (command input : String) (cwd : Option System.FilePath := none) : IO (RunningChild × Task (Except IO.Error IO.Process.Output)) := do
  let (child,task) ← launchShellWithMode (← localMode.get) command input cwd
  return (child,if onWindows then task.map (·.map lfOutput) else task)

def startShell (id command : String) (filter inline : Bool) : IO Unit := do
  let w ← getWindow id
  if w.job.isSome then alert id "Shell" "A command is already running. Cancel it first."; return
  let rs ← ranges id
  if filter && rs.size != 1 then alert id "Filter Selection" "Select one continuous range first."; return
  if !filter && !inline && (← windows.get).size >= maxWindows then
    throw <| IO.userError "Execute Command shows its output in a new window, and 4 windows are already open. Close one first. The command was not run."
  let input ← if filter then selected id else pure ""
  let (child,task) ← launchShell command input (if w.doc.path == "" then none else (System.FilePath.mk w.doc.path).parent)
  let before ← contents id
  let rs ← if inline then pure #[(← textCall id #["index","insert lineend"],← textCall id #["index","insert lineend"])] else pure rs
  change id fun c => {c with job:=some {child,task,before,ranges:=rs,filter,inline}}
  feedback id "Shell command running…"
  cmd #["after","100",← actionScript id #["pollshell"]]

/-- A bar above the text, not a modal dialog: a dialog took the focus while the
    user was typing, and the next keystrokes were lost (WIN-2, #38). The text wraps,
    so it is never cut off beside the buttons (#48). -/
def showNotice (id text : String) (buttons : Array (String × String × String)) : IO Unit := do
  let bar := id++".notice"
  clearNotice id
  cmd #["frame",bar,"-background","#fff3c4"]
  cmd #["label",bar++".text","-background","#fff3c4","-anchor","w","-justify","left","-text",text]
  -- Packed from the right: the last button listed is the rightmost.
  for (name,label,action) in buttons.toList.reverse do
    cmd #["button",bar++"."++name,"-text",label,"-command",s!"destroy {bar}; "++action]
    cmd #["pack",bar++"."++name,"-side","right","-padx","4","-pady","3"]
  cmd #["pack",bar++".text","-side","left","-fill","x","-expand","1","-padx","8"]
  cmd #["bind",bar++".text","<Configure>","%W configure -wraplength [expr {max(100,%w-4)}]"]
  cmd #["pack",bar,"-before",id++".frame","-fill","x"]
  cmd #["bell"]

/-- Size and modification time; the file is read only when they change (#41). -/
def fileStamp (path : String) : IO String := do
  try
    let m ← (System.FilePath.mk path).metadata
    return s!"{m.byteSize} {m.modified.sec} {m.modified.nsec}"
  catch _ => return ""

def checkExternal (id : String) : IO Unit := do
  let w ← getWindow id
  if w.doc.path == "" || w.busy || (← tk #["grab","current",id]) != "" then return
  let stamp ← fileStamp w.doc.path
  if stamp != "" && stamp == w.stamp && !w.unavailable then return
  change id fun c => {c with busy:=true}
  try
    let current ← readOptional w.doc.path
    if current.isNone then
      if w.doc.original.isSome && !w.unavailable then
        change id fun c => {c with unavailable:=true}
        showNotice id "The file is no longer available (deleted, moved or renamed by another program). Your open text has been kept; Save writes it again." #[("ok","OK","")]
      return
    change id fun c => {c with unavailable:=false,stamp}
    if current == w.seen then return
    change id fun c => {c with seen:=current}
    if current == w.doc.original then return
    -- Reload goes through Revert, which still asks before discarding unsaved changes.
    showNotice id "This file was changed by another program. Reload it, or keep your version: Save will ask before replacing the other one."
      #[("reload","Reload",← actionScript id #["revert"]),("keep","Keep My Version","")]
  catch e =>
    if !w.unavailable then
      change id fun c => {c with unavailable:=true}
      showNotice id (toString e++" Your open text has been kept.") #[("ok","OK","")]
  finally change id fun c => {c with busy:=false}

-- Classic bindings retained from the original editor.
def shortcuts : Array (String × Array String) := #[
  ("Control-n", #["new"]),
  ("Control-Shift-N", #["new"]),
  ("Control-o", #["open"]),
  ("Control-y", #["open_selected"]),
  ("Control-w", #["close"]),
  ("Control-s", #["save"]),
  ("Control-Shift-S", #["save","1"]),
  ("Control-Shift-E", #["revert"]),
  ("Alt-i", #["include_file"]),
  ("Control-p", #["print_text"]),
  ("Control-q", #["quit_all"]),
  ("Control-z", #["undo","0"]),
  ("Control-Shift-Z", #["undo","1"]),
  ("Control-x", #["clipboard","cut"]),
  ("Control-c", #["clipboard","copy"]),
  ("Control-v", #["clipboard","paste"]),
  ("Control-Shift-V", #["paste_column"]),
  ("Control-a", #["select_all"]),
  ("Control-9", #["shift_indent","-4"]),
  ("Control-0", #["shift_indent","4"]),
  ("Control-Shift-parenleft", #["shift_indent","-1"]),
  ("Control-Shift-parenright", #["shift_indent","1"]),
  ("Control-6", #["change_case","0"]),
  ("Control-Shift-asciicircum", #["change_case","1"]),
  ("Control-j", #["fill_paragraph"]),
  ("Control-Alt-l", #["insert_text","\u000c"]),
  ("Control-Alt-i", #["insert_control"]),
  ("Control-f", #["find_dialog","0"]),
  ("Control-Shift-F", #["find_dialog","1"]),
  ("Control-g", #["find_next","0"]),
  ("Control-Shift-G", #["find_next","1"]),
  ("Control-h", #["find_selection","0"]),
  ("Control-Shift-H", #["find_selection","1"]),
  ("Control-i", #["incremental_search","0"]),
  ("Control-Shift-I", #["incremental_search","1"]),
  ("Control-r", #["find_dialog","0","1"]),
  ("Control-Shift-R", #["find_dialog","1","1"]),
  ("Control-t", #["replace_again","0","1"]),
  ("Control-Shift-T", #["replace_again","1","1"]),
  ("Alt-t", #["replace_again","0","0"]),
  ("Alt-Shift-T", #["replace_again","1","0"]),
  ("Control-l", #["go_to_line"]),
  ("Control-e", #["go_to_selected"]),
  ("Alt-m", #["mark_dialog","0","0"]),
  ("Alt-g", #["mark_dialog","1","0"]),
  ("Alt-Shift-G", #["mark_dialog","1","1"]),
  ("Control-m", #["match_bracket","0"]),
  ("Control-Shift-M", #["match_bracket","1"]),
  ("Control-d", #["find_definition","0"]),
  ("Control-apostrophe", #["find_definition","1"]),
  ("Alt-a", #["toggle_status"]),
  ("Insert", #["toggle_overtype"]),
  ("Alt-r", #["shell_command","1"]),
  ("Alt-x", #["shell_command","0"]),
  ("Control-KP_Enter", #["shell_line"]),
  ("Control-period", #["cancel_operation"]),
  ("Alt-k", #["toggle_record"]),
  ("Control-k", #["replay"]),
  ("Control-comma", #["repeat_action"]),
  ("Control-2", #["split_pane"]),
  ("Control-1", #["close_pane"]),
  ("Control-plus", #["change_font_size","1"]),
  ("Control-equal", #["change_font_size","1"]),
  ("Control-minus", #["change_font_size","-1"]),
  ("Control-KP_Add", #["change_font_size","1"]),
  ("Control-KP_Subtract", #["change_font_size","-1"]),
  ("Control-Prior", #["switch_document","-1"]),
  ("Control-Next", #["switch_document","1"]),
  ("Alt-Home", #["switch_document","0"]),
  ("Control-slash", #["select_all"]),
  ("Control-backslash", #["deselect"]),
  ("Control-u", #["delete_span","start"]),
  ("Control-BackSpace", #["delete_span","word"]),
  ("Control-Delete", #["delete_span","end"]),
  ("Control-Insert", #["clipboard","copy"]),
  ("Shift-Insert", #["clipboard","paste"]),
  ("Shift-Delete", #["clipboard","cut"]),
  ("Control-Shift-Insert", #["primary_to_cursor","0","0"]),
  ("Control-Shift-Delete", #["primary_to_cursor","1","0"]),
  ("Control-Alt-Shift-Insert", #["primary_to_cursor","0","1"]),
  ("Control-Alt-Shift-Delete", #["primary_to_cursor","1","1"]),
  ("Control-Return", #["newline","1"]),
  ("Shift-Return", #["newline","0"]),
  ("Control-Tab", #["insert_text","\t"]),
  ("Escape", #["cancel_operation"]),
  ("F10", #["activate_menu"]),
  ("F1", #["shortcut_help"]),
  ("Undo", #["undo","0"]),
  ("Redo", #["undo","1"]),
  ("Copy", #["clipboard","copy"]),
  ("Cut", #["clipboard","cut"]),
  ("Paste", #["clipboard","paste"]),
  ("Cancel", #["cancel_operation"]),
  ("Left", #["move_key","Left","0","0","0"]),
  ("Shift-Left", #["move_key","Left","0","1","0"]),
  ("Alt-Shift-Left", #["move_key","Left","0","1","1"]),
  ("Control-Left", #["move_key","Left","1","0","0"]),
  ("Control-Shift-Left", #["move_key","Left","1","1","0"]),
  ("Control-Alt-Shift-Left", #["move_key","Left","1","1","1"]),
  ("Right", #["move_key","Right","0","0","0"]),
  ("Shift-Right", #["move_key","Right","0","1","0"]),
  ("Alt-Shift-Right", #["move_key","Right","0","1","1"]),
  ("Control-Right", #["move_key","Right","1","0","0"]),
  ("Control-Shift-Right", #["move_key","Right","1","1","0"]),
  ("Control-Alt-Shift-Right", #["move_key","Right","1","1","1"]),
  ("Up", #["move_key","Up","0","0","0"]),
  ("Shift-Up", #["move_key","Up","0","1","0"]),
  ("Alt-Shift-Up", #["move_key","Up","0","1","1"]),
  ("Control-Up", #["move_key","Up","1","0","0"]),
  ("Control-Shift-Up", #["move_key","Up","1","1","0"]),
  ("Control-Alt-Shift-Up", #["move_key","Up","1","1","1"]),
  ("Down", #["move_key","Down","0","0","0"]),
  ("Shift-Down", #["move_key","Down","0","1","0"]),
  ("Alt-Shift-Down", #["move_key","Down","0","1","1"]),
  ("Control-Down", #["move_key","Down","1","0","0"]),
  ("Control-Shift-Down", #["move_key","Down","1","1","0"]),
  ("Control-Alt-Shift-Down", #["move_key","Down","1","1","1"]),
  ("Home", #["move_key","Home","0","0","0"]),
  ("Shift-Home", #["move_key","Home","0","1","0"]),
  ("Alt-Shift-Home", #["move_key","Home","0","1","1"]),
  ("Control-Home", #["move_key","Home","1","0","0"]),
  ("Control-Shift-Home", #["move_key","Home","1","1","0"]),
  ("Control-Alt-Shift-Home", #["move_key","Home","1","1","1"]),
  ("End", #["move_key","End","0","0","0"]),
  ("Shift-End", #["move_key","End","0","1","0"]),
  ("Alt-Shift-End", #["move_key","End","0","1","1"]),
  ("Control-End", #["move_key","End","1","0","0"]),
  ("Control-Shift-End", #["move_key","End","1","1","0"]),
  ("Control-Alt-Shift-End", #["move_key","End","1","1","1"]),
  ("Prior", #["move_key","Prior","0","0","0"]),
  ("Shift-Prior", #["move_key","Prior","0","1","0"]),
  ("Alt-Shift-Prior", #["move_key","Prior","0","1","1"]),
  ("Control-Shift-Prior", #["move_key","Prior","1","1","0"]),
  ("Control-Alt-Shift-Prior", #["move_key","Prior","1","1","1"]),
  ("Next", #["move_key","Next","0","0","0"]),
  ("Shift-Next", #["move_key","Next","0","1","0"]),
  ("Alt-Shift-Next", #["move_key","Next","0","1","1"]),
  ("Control-Shift-Next", #["move_key","Next","1","1","0"]),
  ("Control-Alt-Shift-Next", #["move_key","Next","1","1","1"]),
  ("BackSpace", #["delete_span","back"]),
  ("Delete", #["delete_span","forward"]),
  ("Return", #["newline","0"]),
  ("KP_Enter", #["newline","0"]),
  ("Tab", #["insert_text","\t"]),
  ("Control-space", #["set_anchor"]),
  ("Shift-Select", #["extend_anchor","0"]),
  ("Control-Shift-space", #["extend_anchor","0"]),
  ("Control-Alt-Shift-space", #["extend_anchor","1"]),
  ("Control-Alt-a", #["insert_text","\u0001"]),
  ("Control-Alt-b", #["insert_text","\u0002"]),
  ("Control-Alt-c", #["insert_text","\u0003"]),
  ("Control-Alt-d", #["insert_text","\u0004"]),
  ("Control-Alt-e", #["insert_text","\u0005"]),
  ("Control-Alt-f", #["insert_text","\u0006"]),
  ("Control-Alt-g", #["insert_text","\u0007"]),
  ("Control-Alt-h", #["insert_text","\u0008"]),
  ("Control-Alt-j", #["insert_text","\n"]),
  ("Control-Alt-k", #["insert_text","\u000b"]),
  ("Control-Alt-n", #["insert_text","\u000e"]),
  ("Control-Alt-o", #["insert_text","\u000f"]),
  ("Control-Alt-p", #["insert_text","\u0010"]),
  ("Control-Alt-q", #["insert_text","\u0011"]),
  ("Control-Alt-r", #["insert_text","\u0012"]),
  ("Control-Alt-s", #["insert_text","\u0013"]),
  ("Control-Alt-t", #["insert_text","\u0014"]),
  ("Control-Alt-u", #["insert_text","\u0015"]),
  ("Control-Alt-v", #["insert_text","\u0016"]),
  ("Control-Alt-w", #["insert_text","\u0017"]),
  ("Control-Alt-x", #["insert_text","\u0018"]),
  ("Control-Alt-y", #["insert_text","\u0019"]),
  ("Control-Alt-z", #["insert_text","\u001a"]),
  ("Control-Alt-bracketleft", #["insert_text","\u001b"]),
  ("Control-Alt-backslash", #["insert_text","\u001c"]),
  ("Control-Alt-bracketright", #["insert_text","\u001d"]),
  ("Control-Alt-asciicircum", #["insert_text","\u001e"]),
  ("Control-Alt-underscore", #["insert_text","\u001f"])
]

-- Tk's %A substitution quotes a command argument, not an expression operand.
-- Receive it in a procedure first so expr sees a variable instead of raw text.
def resourceGuardScript : String := include_str "../TCL/resource_guard.tcl"

def initializePolicy : IO Unit := do
  script resourceGuardScript
  -- Tk's send lets any X client run Tcl here, even in Local mode (#30).
  script "if {[llength [info commands send]]} {rename send {}}"
  -- Windows' native message box opens in the middle of the screen. Tk's own one, which
  -- Linux uses too, is centred on and owned by (transient for) its -parent window.
  if onWindows then script "proc ::tk_messageBox {args} {::tk::MessageBox {*}$args}"
  cmd #["set","::leanedit::local",if ← localMode.get then "1" else "0"]
  cmd #["set","::leanedit::localChoice",if ← localMode.get then "1" else "0"]
  cmd #["set","::leanedit::textLimit",toString maxTextBytes]
  cmd #["set","::leanedit::savePreferences",preferenceBit (← preferences.get).saveFile]

def setLocalMode (enabled : Bool) : IO Unit := do
  try
    if enabled && !(← localMode.get) then
      if (← exportUsed.get) || truth (← tk #["set","::leanedit::exported"]) || (← windows.get).any (·.job.isSome) then
        throw <| IO.userError "Exports have already run in this session. Restart LeanEdit to enter Local mode. Previously exported data cannot be recalled."
    localMode.set enabled
    cmd #["set","::leanedit::local",if enabled then "1" else "0"]
  finally
    cmd #["set","::leanedit::localChoice",if ← localMode.get then "1" else "0"]

def keyHandlerScript : String :=
  "proc ::editorKey {id character state} {\n" ++
  "  if {$character ne {} && ($state & 12) == 0} {\n" ++
  "    editor $id insert_text $character\n" ++
  "    return -code break\n" ++
  "  }\n" ++
  "}"

def installBindings (id pane : String) : IO Unit := do
  cmd #["::leanedit::wrapText",pane,id]
  script keyHandlerScript
  let tag := "EditorKeys"++pane
  cmd #["bindtags",pane,← tk #["list","LeanEditActivate"++id,tag,pane,"Text",id,"all"]]
  for (key,args) in shortcuts do
    let pattern := if ["Copy","Cut","Paste"].contains key then "<<"++key++">>" else "<"++key++">"
    bindAction tag pattern id args
    if onMac && (key.splitOn "Control-").length > 1 then
      bindAction tag ("<"++key.replace "Control-" "Command-"++">") id args
  cmd #["bind",pane,"<FocusIn>",← actionScript id #["focus",pane]]
  cmd #["bind",tag,"<KeyPress>","::editorKey "++id++" %A %s"]
  cmd #["bind",tag,"<Button-1>",s!"editor {id} mouse {pane} %x %y; break"]
  for pattern in ["<Double-Button-1>","<Triple-Button-1>","<Shift-Button-1>","<Double-Shift-Button-1>","<Triple-Shift-Button-1>","<Control-Button-1>"] do
    bindAction tag pattern id #["focus",pane] false
  bindAction pane "<KeyRelease>" id #["status"] false
  bindAction pane "<ButtonRelease-1>" id #["status"] false
  bindAction pane "<<Modified>>" id #["modified"] false
  cmd #[pane,"tag","configure","rectsel","-background","#9ac7ef","-foreground","#171717"]

def menuItems : List (String × List (String × Array String × String)) := [
  ("File",[("New",#["new"],"Cmd+N"),("Open…",#["open"],"Cmd+O"),("Open Selected",#["open_selected"],"Cmd+Y"),
    ("Include File…",#["include_file"],""),("Save",#["save"],"Cmd+S"),("Save As…",#["save","1"],"Shift+Cmd+S"),
    ("Revert",#["revert"],""),("Close",#["close"],"Cmd+W"),("Print…",#["print_text"],"Cmd+P"),("Quit",#["quit_all"],"Cmd+Q")]),
  ("Edit",[("Undo",#["undo","0"],"Cmd+Z"),("Redo",#["undo","1"],"Shift+Cmd+Z"),
    ("Cut",#["clipboard","cut"],"Cmd+X"),("Copy",#["clipboard","copy"],"Cmd+C"),("Paste",#["clipboard","paste"],"Cmd+V"),
    ("Paste Column",#["paste_column"],""),("Select All",#["select_all"],"Cmd+A"),("Shift Left",#["shift_indent","-4"],""),
    ("Shift Right",#["shift_indent","4"],""),("Uppercase",#["change_case","0"],""),("Lowercase",#["change_case","1"],""),
    ("Fill Paragraph",#["fill_paragraph"],"Cmd+J")]),
  ("Search",[("Find / Replace…",#["find_dialog"],"Cmd+F"),("Find Next",#["find_next","0"],"Cmd+G"),
    ("Find Previous",#["find_next","1"],"Shift+Cmd+G"),("Find Selection",#["find_selection"],"Cmd+H"),
    ("Incremental Search",#["incremental_search"],"Cmd+I"),("Go to Line…",#["go_to_line"],"Cmd+L"),
    ("Set Mark…",#["mark_dialog","0"],""),("Go to Mark…",#["mark_dialog","1"],""),
    ("Find Matching",#["match_bracket"],"Cmd+M"),("Find Definition",#["find_definition"],"Cmd+D"),
    ("Call Tip",#["find_definition","1"],"Cmd+'")]),
  ("Preferences",[("Local mode and limits…",#["limits_help"],""),("Wrap Lines",#["wrap"],""),("Show / Hide Status",#["toggle_status"],""),
    ("Increase Font Size",#["change_font_size","1"],"Cmd++"),("Decrease Font Size",#["change_font_size","-1"],"Cmd+-")]),
  ("Shell",[("Execute Command…",#["shell_command","0"],""),("Filter Selection…",#["shell_command","1"],""),
    ("Execute Current Line",#["shell_line"],""),("Cancel",#["cancel_operation"],"Cmd+.")]),
  ("Macro",[("Learn / Finish",#["toggle_record"],""),("Replay",#["replay"],"Cmd+K"),("Repeat…",#["repeat_action"],"")]),
  ("Window",[("Split Pane",#["split_pane"],"Cmd+2"),("Close Pane",#["close_pane"],"Cmd+1"),
    ("Next Document",#["switch_document","1"],""),("Previous Document",#["switch_document","-1"],"")]),
  ("Help",[("Keyboard Shortcuts",#["shortcut_help"],"F1"),("About LeanEdit",#["about"],"")])]

/-- A Tk key name as the menus write it: "Control-Shift-S" becomes "Shift+Ctrl+S". -/
def keyLabel (key : String) : String :=
  let names := [("Control","Ctrl"),("parenleft","("),("parenright",")"),("asciicircum","^"),
    ("apostrophe","'"),("period","."),("comma",","),("slash","/"),("backslash","\\"),("plus","+"),
    ("equal","="),("minus","-"),("at","@"),("bracketleft","["),("bracketright","]"),("underscore","_"),
    ("Prior","Page Up"),("Next","Page Down"),("KP_Enter","Keypad Enter"),("KP_Add","Keypad +"),
    ("KP_Subtract","Keypad -"),("Return","Enter"),("BackSpace","Backspace"),("space","Space")]
  let parts := (key.splitOn "-").map fun part => (names.lookup part).getD (if part.length == 1 then part.toUpper else part)
  "+".intercalate ((parts.filter (· == "Shift")) ++ parts.filter (· != "Shift"))

/-- What a shortcut does, in the words of the menus ("File > Save As…"). A trailing "0"
    argument is the default, so ["find_next","0"] is the menu's Find Next. Bindings with
    no menu item are described in the same style. -/
def shortcutDescription (args : Array String) : String :=
  let plain (a : Array String) : List String := (a.toList.reverse.dropWhile (· == "0")).reverse
  let fromMenu := menuItems.findSome? fun (menu,items) =>
    items.findSome? fun (label,menuArgs,_) => if plain menuArgs == plain args then some (menu++" > "++label) else none
  match fromMenu, args.toList with
  | some text, _ => text
  | none, ["find_dialog","1"] => "Search > Find / Replace…, searching backward"
  | none, ["find_dialog","0","1"] => "Search > Find / Replace…, Enter replaces"
  | none, ["find_dialog","1","1"] => "Search > Find / Replace…, searching backward, Enter replaces"
  | none, ["find_selection","1"] => "Search > Find Selection, backward"
  | none, ["incremental_search","1"] => "Search > Incremental Search, backward"
  | none, ["replace_again","0","1"] => "Replace the match, then find the next one"
  | none, ["replace_again","1","1"] => "Replace the match, then find the previous one"
  | none, ["replace_again","0","0"] => "Replace the next match"
  | none, ["replace_again","1","0"] => "Replace the previous match"
  | none, ["go_to_selected"] => "Go to the line number (line or line:column) that is selected"
  | none, ["mark_dialog","1","1"] => "Search > Go to Mark…, extending the selection"
  | none, ["match_bracket","1"] => "Select to the matching bracket"
  | none, ["shift_indent","-1"] => "Shift Left by one space"
  | none, ["shift_indent","1"] => "Shift Right by one space"
  | none, ["insert_control"] => "Insert a control character by its number…"
  | none, ["insert_text","\t"] => "Insert a Tab"
  | none, ["insert_text",c] =>
    let n := c.front.toNat
    if c.length == 1 && (n < 32 || n == 127) then
      s!"Insert control character {n} (^{String.singleton (Char.ofNat (if n == 127 then 63 else n+64))})"
    else "Insert text"
  | none, ["newline","1"] => "New line, keeping the indentation"
  | none, ["newline","0"] => "New line, without indentation"
  | none, ["toggle_overtype"] => "Switch between Insert and Overtype"
  | none, ["switch_document","0"] => "Switch to the document used before"
  | none, ["deselect"] => "Deselect"
  | none, ["delete_span","start"] => "Delete to the start of the line"
  | none, ["delete_span","word"] => "Delete the word before the cursor"
  | none, ["delete_span","end"] => "Delete to the end of the line"
  | none, ["primary_to_cursor","0","0"] => "Copy the selected text to the cursor"
  | none, ["primary_to_cursor","1","0"] => "Move the selected text to the cursor"
  | none, ["primary_to_cursor","0","1"] => "Copy the selected text to the cursor, as a column"
  | none, ["primary_to_cursor","1","1"] => "Move the selected text to the cursor, as a column"
  | none, ["activate_menu"] => "Open the File menu"
  | none, ["move_key",key,control,shift,rect] =>
    let ctrl := control == "1"
    let motion := match key with
      | "Left" => if ctrl then "Move one word left" else "Move one character left"
      | "Right" => if ctrl then "Move one word right" else "Move one character right"
      | "Up" => if ctrl then "Move to the previous blank line" else "Move one line up"
      | "Down" => if ctrl then "Move to the next blank line" else "Move one line down"
      | "Home" => if ctrl then "Move to the start of the document" else "Move to the start of the line"
      | "End" => if ctrl then "Move to the end of the document" else "Move to the end of the line"
      | "Prior" => if ctrl then "Scroll one page left" else "Move one page up"
      | "Next" => if ctrl then "Scroll one page right" else "Move one page down"
      | _ => "Move the cursor"
    motion ++ (if rect == "1" then ", selecting a rectangle (column)" else if shift == "1" then ", extending the selection" else "")
  | none, ["delete_span","back"] => "Delete the character before the cursor"
  | none, ["delete_span","forward"] => "Delete the character after the cursor"
  | none, ["set_anchor"] => "Start a selection at the cursor"
  | none, ["extend_anchor","0"] => "Select from the selection start to the cursor"
  | none, ["extend_anchor","1"] => "Select a rectangle (column) from the selection start to the cursor"
  | none, _ => "(" ++ " ".intercalate args.toList ++ ")"

-- Rebuild on posting, so opening, closing, renaming and dirty-state changes
-- never leave stale document entries. Tcl list construction quotes filenames.
def refreshWindowMenu (id : String) : IO Unit := do
  let menu := id++".menu.documents"
  cmd #[menu,"delete","0","end"]
  for (caption,items) in menuItems do
    if caption == "Window" then
      for (label,args,accelerator) in items do
        cmd #[menu,"add","command","-label",label,"-accelerator",accelLabel accelerator,
          "-command",← actionScript id args]
  cmd #[menu,"add","separator"]
  for w in ← windows.get do
    let name := displayName w ("Untitled "++(w.id.drop 2).toString)
    let label := (if ← dirty w.id then "* " else "") ++ name
    cmd #[menu,"add","command","-label",label,
      "-command",← actionScript w.id #["activate"]]

/-- Shell commands and Print are refused in Local mode, so their menu entries are
    greyed out instead of asking for a command first. -/
def exportMenuItems : List (String × String) :=
  [("file","Print…"),("shell","Execute Command…"),("shell","Filter Selection…"),("shell","Execute Current Line")]
def refreshExportMenus : IO Unit := do
  let state := if ← localMode.get then "disabled" else "normal"
  for w in ← windows.get do
    for (menu,label) in exportMenuItems do
      cmd #[w.id++".menu."++menu,"entryconfigure",label,"-state",state]

/-- Where a new window opens on Windows, as (height, x, y); the width stays 950.
    Windows itself cascades new windows down to the bottom of the screen, not of the
    work area (the screen without the taskbar), so the status bar of the first window
    often opened under the taskbar. Instead, window number `count` (0 to 3) opens
    30 pixels further right and down than the one before, and all four keep their
    title bar, menu bar and status bar inside the work area. `frameWidth` and
    `frameHeight` are what the borders, title bar and menu bar add to the size Tk is
    given. -/
def windowsPlacement (workWidth workHeight frameWidth frameHeight count : Nat) : Nat × Nat × Nat :=
  let y := 30 + 30 * (count % maxWindows)
  let height := max 300 (min 700 (workHeight - frameHeight - 30 * maxWindows))
  (height, min y (workWidth - 950 - frameWidth), y)

/-- The geometry of a new window: 950x700, placed by the window manager, except on
    Windows (see `windowsPlacement`). There the work area is taken as the screen less
    36 points for a taskbar at the bottom (48 pixels at 100 % scale, as on Windows 11).
    Tk's `wm maxsize` is no help: on Windows 11 it gave the whole screen. At 100 % scale
    the frame adds about 16x60 pixels (12x45 points). The GUI self-test sets
    windowsOnly := false. -/
def newWindowGeometry (windowsOnly := true) : IO String := do
  if windowsOnly && !onWindows then return "950x700"
  let pixels (size : String) : IO Nat := do return number (← tk #["winfo","pixels",".",size])
  let workWidth := number (← tk #["winfo","screenwidth","."])
  let workHeight := number (← tk #["winfo","screenheight","."]) - (← pixels "36p")
  let (height, x, y) := windowsPlacement workWidth workHeight (← pixels "12p") (← pixels "45p") (← windows.get).size
  return s!"950x{height}+{x}+{y}"

def newWindow (doc : Document := {}) : IO String := do
  if (← windows.get).size >= maxWindows then
    throw <| IO.userError "LeanEdit can have at most 4 windows open. Close one first."
  withBudget ((← windows.get).size + 1) maxWindows (pure ())
  withBudget doc.text.utf8ByteSize maxTextBytes (pure ())
  serial.modify (·+1)
  let id := s!".e{← serial.get}"
  let pane := id++".frame.t0"
  cmd #["toplevel",id]; cmd #["wm","geometry",id,← newWindowGeometry]; cmd #["wm","minsize",id,"500","300"]
  cmd #["wm","protocol",id,"WM_DELETE_WINDOW",← actionScript id #["close"]]
  cmd #["frame",id++".frame"]; cmd #["pack",id++".frame","-fill","both","-expand","1"]
  cmd #["grid","rowconfigure",id++".frame","0","-weight","1"]
  cmd #["grid","columnconfigure",id++".frame","0","-weight","1"]
  cmd #["text",pane,"-undo","1","-maxundo","100","-wrap","none","-font",← monoFont 13,"-background","#fffff4",
    "-foreground","#171717","-insertbackground","#171717","-exportselection","0","-selectbackground","#9ac7ef",
    "-selectforeground","#171717","-inactiveselectbackground","#9ac7ef","-padx","8","-pady","6"]
  cmd #["grid",pane,"-row","0","-column","0","-sticky","nsew"]
  cmd #["scrollbar",id++".frame.v"]; cmd #["scrollbar",id++".frame.h","-orient","horizontal"]
  cmd #["grid",id++".frame.v","-row","0","-column","1","-sticky","ns"]
  cmd #["grid",id++".frame.h","-row","1","-column","0","-sticky","ew"]
  cmd #["label",id++".status","-anchor","w","-relief","sunken","-padx","6"]
  -- Packed before the expanding text frame, so a small window shrinks the text, not the status bar.
  cmd #["pack",id++".status","-side","bottom","-fill","x","-before",id++".frame"]
  cmd #["menu",id++".menu","-tearoff","0"]; cmd #[id,"configure","-menu",id++".menu"]
  for (caption,items) in menuItems do
    let m := id++".menu."++(if caption == "Window" then "documents" else caption.toLower)
    cmd #["menu",m,"-tearoff","0"]; cmd #[id++".menu","add","cascade","-label",caption,"-menu",m]
    for (label,args,accelerator) in items do
      cmd #[m,"add","command","-label",label,"-accelerator",accelLabel accelerator,"-command",← actionScript id args]
  cmd #[id++".menu.preferences","insert","0","checkbutton","-label","Local mode",
    "-variable","::leanedit::localChoice","-command",← actionScript id #["toggle_local"]]
  cmd #[id++".menu.preferences","insert","1","checkbutton","-label","Save preference file: ON/OFF",
    "-variable","::leanedit::savePreferences","-command",← actionScript id #["toggle_save_preferences"]]
  let prefs ← preferences.get
  cmd #[pane,"configure","-wrap",if prefs.wrapLines then "word" else "none","-font",← monoFont prefs.fontSize]
  if !prefs.showStatus then cmd #["pack","forget",id++".status"]
  windows.modify (·.push {id,pane,panes:=#[pane],font:=prefs.fontSize})
  refreshExportMenus
  cmd #[id++".menu.documents","configure","-postcommand",← actionScript id #["window_menu"]]
  bindAction ("LeanEditActivate"++id) "<ButtonPress>" id #["activate"] false
  for widget in #[id,id++".frame",id++".frame.v",id++".frame.h",id++".status"] do
    let tags ← words (← tk #["bindtags",widget])
    cmd #["bindtags",widget,← tk (#["list","LeanEditActivate"++id] ++ tags)]
  installBindings id pane
  focusPane id pane
  install id doc
  cmd #["after","1500",← actionScript id #["watch"]]
  return id

def openFile (id path : String) : IO String := do
  let doc ← tryCatch (do let doc ← openDocument path; ensureShowable doc; pure doc)
    fun e => throw <| IO.userError s!"{path}: {e}"
  if let some existing := (← windows.get).find? (·.doc.path == doc.path) then
    activateWindow existing.id; return existing.id
  let w ← getWindow id
  if w.doc.path != "" || (← dirty id) then return ← newWindow doc
  install id doc
  return id

def layoutPanes (id : String) : IO Unit := do
  let w ← getWindow id
  for (pane,row) in w.panes.toList.zipIdx do
    cmd #["grid",pane,"-row",toString row,"-column","0","-sticky","nsew"]
    cmd #["grid","rowconfigure",id++".frame",toString row,"-weight","1"]
  cmd #["grid",id++".frame.v","-rowspan",toString w.panes.size]
  cmd #["grid",id++".frame.h","-row",toString w.panes.size]
  cmd #["grid","rowconfigure",id++".frame",toString w.panes.size,"-weight","0"]
  focusPane id w.pane

def splitPane (id : String) : IO Unit := do
  let w ← getWindow id
  withBudget (w.panes.size + 1) maxPanes (pure ())
  serial.modify (·+1)
  let pane := id++s!".frame.p{← serial.get}"
  textCmd id #["peer","create",pane,"-font",← monoFont w.font,"-background","#fffff4","-foreground","#171717",
    "-insertbackground","#171717","-selectbackground","#9ac7ef","-selectforeground","#171717",
    "-inactiveselectbackground","#9ac7ef","-exportselection","0","-wrap",← textCall id #["cget","-wrap"],"-padx","8","-pady","6"]
  change id fun c => {c with pane,panes:=c.panes.push pane}
  installBindings id pane; layoutPanes id; cmd #["focus",pane]

def closePane (id : String) : IO Unit := do
  let w ← getWindow id
  if w.panes.size <= 1 then return
  let panes := w.panes.filter (· != w.pane)
  change id fun c => {c with panes,pane:=panes[0]!}
  for pattern in ← words (← tk #["bind","EditorKeys"++w.pane]) do
    cmd #["bind","EditorKeys"++w.pane,pattern,""]
  cmd #["destroy",w.pane]; layoutPanes id; cmd #["focus",panes[0]!]

def closeWindow (id : String) : IO Unit := do
  cancelOperation id
  for pane in (← getWindow id).panes do
    for pattern in ← words (← tk #["bind","EditorKeys"++pane]) do
      cmd #["bind","EditorKeys"++pane,pattern,""]
  cmd #["unset","-nocomplain","::leanedit::undoBytes("++id++")","::leanedit::undoOps("++id++")"]
  windows.modify (·.filter (·.id != id))
  cmd #["destroy",id]
  cmd #["bind","LeanEditActivate"++id,"<ButtonPress>",""]
  if (← windows.get).isEmpty then cmd #["destroy","."]

def pollShell (id : String) : IO Unit := do
  let some job := (← getWindow id).job | return
  if !(← IO.hasFinished job.task) then
    cmd #["after","100",← actionScript id #["pollshell"]]; return
  change id fun c => {c with job:=none}
  let out ← IO.ofExcept job.task.get
  if out.exitCode != 0 then alert id "Shell command failed" s!"Exit status {out.exitCode}\n{out.stderr}"; return
  if (job.filter || job.inline) && (← contents id) == job.before then
    textCmd id #["edit","separator"]
    textCmd id #["replace",job.ranges[0]!.1,job.ranges[0]!.2,(if job.inline then "\n" else "")++plainNewlines out.stdout]
    textCmd id #["edit","separator"]
  else if out.stdout != "" then
    let result ← newWindow
    insertText result out.stdout
  if out.stderr != "" then alert id "Shell output (stderr)" out.stderr
  feedback id "Shell command finished."

def definition (id : String) (tip : Bool) : IO Unit := do
  let mut name ← selected id
  if name == "" then name ← textCall id #["get","insert wordstart","insert wordend"]
  name := trim name
  if name == "" then return
  let w ← getWindow id
  let mut folder ← if w.doc.path == "" then IO.currentDir else pure ((System.FilePath.mk w.doc.path).parent.getD ".")
  let mut tags := ""
  repeat
    if ← (folder / "tags").pathExists then tags := (folder / "tags").toString; break
    let parent := folder.parent.getD folder
    if parent == folder then break
    folder := parent
  if tags == "" then tags ← tk #["tk_getOpenFile","-parent",id,"-title","Choose a ctags file"]
  if tags == "" then return
  let data := (← openDocument tags).text
  for line in data.splitOn "\n" do
    let parts := line.splitOn "\t" |>.toArray
    if parts.size < 3 || parts[0]! != name then continue
    let path := ((System.FilePath.mk tags).parent.getD "." / parts[1]!).toString
    let address := (parts[2]!.splitOn ";\"")[0]!
    let doc ← openDocument path
    let lines := doc.text.splitOn "\n" |>.toArray
    let mut row := address.toNat?.getD 0
    if row == 0 then
      if !(address.startsWith "/^" && address.endsWith "$/") then
        alert id "Definition" "This tags entry needs a numeric line or a /^literal line$/ address."; return
      let literal := charSlice address 2 (address.length-2) |>.replace "\\/" "/" |>.replace "\\\\" "\\"
      for i in [0:lines.size] do
        if lines[i]! == literal then row := i+1; break
    if row == 0 then alert id "Definition" "The definition was not found in the source file."; return
    if tip then alert id ("Call Tip — "++name) (join ((lines.toList.drop (row-1)).take 5))
    else
      let target ← openFile id path
      textCmd target #["mark","set","insert",s!"{row}.0"]; textCmd target #["see","insert"]
    return
  alert id "Definition" ("No tags entry for "++name)

/-- The print preview page. The newline after `<pre>` is consumed by the HTML
parser, so a document's own leading blank line survives; `overflow-wrap` breaks
lines that have no spaces; HTML parsers discard U+0000, so NUL prints as ␀. -/
def printPage (value : String) : String :=
  let escape := fun s : String => s.replace "&" "&amp;" |>.replace "<" "&lt;" |>.replace ">" "&gt;" |>.replace "\"" "&quot;" |>.replace "\u0000" "␀"
  "<!doctype html><meta charset='utf-8'><title>Print — LeanEdit</title><style>pre{white-space:pre-wrap;overflow-wrap:anywhere;font:12px monospace}</style><pre>\n"++escape value++"</pre>"

initialize printFiles : IO.Ref (Array String) ← IO.mkRef #[]

/-- Delete the print previews written in this session (#39). -/
def removePrintFiles : IO Unit := do
  for path in ← printFiles.get do
    try IO.FS.removeFile path catch _ => pure ()
  printFiles.set #[]

def printTextWithMode (localOnly : Bool) (id : String) : IO Unit := withExport localOnly do
  exportUsed.set true
  let value ← selected id
  let value ← if value == "" then contents id else pure value
  withBudget (6 * value.utf8ByteSize + 1024) maxFileBytes (pure ())
  let (handle,path) ← IO.FS.createTempFile
  handle.putStr (printPage value)
  handle.flush
  let html := path.toString++".html"
  IO.FS.rename path html
  printFiles.modify (·.push html)
  if onMac then discard <| IO.Process.output {cmd:="/usr/bin/open",args:=#[html]}
  else
    -- xdg-open may hand the file to a browser that inherits its pipes, so
    -- detach completely instead of collecting output; reap it in the background.
    let child ← IO.Process.spawn {cmd:="xdg-open",args:=#[html],stdin:=.null,stdout:=.null,stderr:=.null}
    discard <| IO.asTask child.wait .dedicated
  alert id "Print" s!"The print preview opened in your browser. Use {if onMac then "Command-P" else "Ctrl+P"} there to print. The preview file is deleted when LeanEdit quits."

def printText (id : String) : IO Unit := do
  printTextWithMode (← localMode.get) id

/-- `~` and `~/…` name the home folder, as in a shell (#34). -/
def expandHome (path : String) : IO String := do
  if path != "~" && !path.startsWith "~/" && !(onWindows && path.startsWith "~\\") then return path
  let home ← if onWindows then IO.getEnv "USERPROFILE" else IO.getEnv "HOME"
  let some home := home | return path
  return home ++ charSlice path 1 path.length

def dispatch (id action : String) (args : Array String) : IO Unit := do
  let a := args[0]?.getD ""
  let b := args[1]?.getD ""
  let w ← getWindow id
  match action with
  | "status" => pure ()
  | "limits_help" => alert id "Local mode and limits" "Local mode is on at startup. Shell and Print are blocked; copy/paste uses a private LeanEdit clipboard. File contents are restricted to local volumes. Other apps and cloud-sync services remain outside this control.\n\nSave preference file is ON by default. Only wrapping, status visibility, font size and this switch are stored. Turning it OFF remembers OFF once, then stops preference writes until re-enabled. No automatic document backups or startup logs are written.\n\nLimits: 16 MiB per file, 8 MiB of editable text, 4 document windows, 2 panes each. Older undo history is discarded at the 8 MiB budget. Oversized input is refused without truncating the file."
  | "toggle_local" =>
    let enabled := truth (← tk #["set","::leanedit::localChoice"])
    let allowed ← if enabled then pure true else do
      pure <| (← message id "Turn off Local mode?" "Shell commands, system clipboard and Print can export document data. Local mode cannot control other apps or cloud-sync services. Allow exports for this session?" "yesno") == "yes"
    if !allowed then cmd #["set","::leanedit::localChoice","1"]
    else setLocalMode enabled
    refreshExportMenus
  | "toggle_save_preferences" =>
    let enabled := truth (← tk #["set","::leanedit::savePreferences"])
    try setSavePreferences enabled
    finally cmd #["set","::leanedit::savePreferences",preferenceBit (← preferences.get).saveFile]
  | "activate" => activateWindow id
  | "window_menu" => refreshWindowMenu id
  | "focus" => focusPane id a
  | "modified" => if truth (← textCall id #["edit","modified"]) then textCmd id #["edit","modified","0"]
  | "mouse" =>
    focusPane id a; deselect id
    let position ← textCall id #["index","@0,"++args[2]!]
    let box ← words (← textCall id #["bbox",position++" lineend"])
    let x := if box.size >= 4 && b.toInt?.getD 0 > box[0]!.toInt?.getD 0 &&
      args[2]!.toInt?.getD 0 >= box[1]!.toInt?.getD 0 && args[2]!.toInt?.getD 0 < box[1]!.toInt?.getD 0 + box[3]!.toInt?.getD 0
      then box[0]! else b
    cmd #["tk::TextButton1",a,x,args[2]!]
    cmd #["focus",a]
  | "insert_text" => insertText id a
  | "newline" =>
    let indentation ← if truth a then pure (leading (← textCall id #["get","insert linestart","insert"])) else pure ""
    insertText id ("\n"++indentation)
  | "insert_control" =>
    if let some value ← ask id "Insert Control Character" "ASCII control code (1–31 or 127, except 13)" "1" then
      if let some n := value.toNat? then
        if n == 0 || n == 13 then
          alert id "Insert Control Character" "Codes 0 (NUL) and 13 (carriage return) cannot be kept in a document, so LeanEdit does not insert them."
        else if n <= 31 || n == 127 then insertText id (String.singleton (Char.ofNat n))
  | "delete_span" => deleteSpan id a
  | "move_key" => moveCursor id a (truth b) (truth (args[2]?.getD "")) (truth (args[3]?.getD ""))
  | "clipboard" => clipboard id a
  | "paste_column" => pasteColumn id (← getClipboard)
  | "primary_to_cursor" =>
    let mut value ← selected id
    if value == "" then
      value ← if ← localMode.get then privateClipboard.get else selectionGet #["selection","get","-selection","PRIMARY"]
    if truth a then
      for (first,last) in (← ranges id).reverse do textCmd id #["delete",first,last]
    deselect id
    if truth b then pasteColumn id value else insertText id value
  | "select_all" => deselect id; textCmd id #["tag","add","sel","1.0","end-1c"]
  | "deselect" => deselect id
  | "set_anchor" =>
    let cursor ← textCall id #["index","insert"]
    change id fun c => {c with anchor:=cursor}
  | "extend_anchor" => selectTo id (← textCall id #["index","insert"]) (truth a)
  | "shift_indent" | "change_case" | "fill_paragraph" => transform id action a
  | "undo" => try textCmd id #["edit",if truth a then "redo" else "undo"] catch _ => cmd #["bell"]
  | "new" => discard <| newWindow
  | "open" =>
    let path ← if a == "" then tk #["tk_getOpenFile","-parent",id] else pure a
    if path != "" then discard <| openFile id path
  | "open_selected" =>
    let mut path ← selected id
    if path == "" then path ← textCall id #["get","insert wordstart","insert wordend"]
    path := trim path
    if (path.startsWith "\"" && path.endsWith "\"") || (path.startsWith "'" && path.endsWith "'") then path := charSlice path 1 (path.length-1)
    path ← expandHome path
    if path != "" then
      if !(System.FilePath.mk path).isAbsolute && !(path.startsWith "~") && w.doc.path != "" then
        path := ((System.FilePath.mk w.doc.path).parent.getD "." / path).toString
      discard <| openFile id path
  | "include_file" =>
    let path ← tk #["tk_getOpenFile","-parent",id]
    if path != "" then insertText id (← openDocument path).text
  | "save" => discard <| save id (truth a)
  | "revert" => reload id
  | "close" => if ← confirmDiscard id then closeWindow id
  | "quit_all" =>
    let all ← windows.get
    for window in all do if !(← confirmDiscard window.id) then return
    for window in all do closeWindow window.id
  | "print_text" => printText id
  | "find_dialog" => findDialog id (truth a) (truth b)
  | "find" | "find_next" =>
    if w.query == "" && !(← widgetExists (id++".find")) then findDialog id (truth a) else search id (truth a)
  | "find_selection" =>
    let value ← selected id
    if value != "" then
      change id fun c => {c with query:=value}
      if ← widgetExists (id++".find") then cmd #["set",id++"_query",value]
      search id (truth a)
  | "incremental_search" =>
    let origin ← textCall id #["index","insert"]
    change id fun c => {c with incrementalOrigin:=origin}
    findDialog id (truth a)
    cmd #["bind",id++".find.query","<KeyRelease>",← actionScript id #["increment",a]]
  | "increment" =>
    deselect id
    textCmd id #["mark","set","insert",w.incrementalOrigin]
    search id (truth a)
  | "replace" => replaceMatches id false (truth a)
  | "replaceall" => replaceMatches id true
  | "replace_again" =>
    if w.query == "" then findDialog id (truth a) true else
      if (← selected id) != w.query then search id (truth a)
      if (← selected id) != w.query then return
      let rs ← ranges id
      let first := rs[0]!.1
      textCmd id #["edit","separator"]
      textCmd id #["replace",first,rs[0]!.2,w.replacement]
      textCmd id #["mark","set","insert",if truth a then first else first++s!"+{w.replacement.length}c"]
      deselect id
      textCmd id #["edit","separator"]
      if truth b then search id (truth a)
  | "closefind" =>
    if ← widgetExists (id++".find") then
      let q ← tk #["set",id++"_query"]; let r ← tk #["set",id++"_replacement"]
      change id fun c => {c with query:=q,replacement:=r}
      cmd #["destroy",id++".find"]
      cmd #["focus",w.pane]
  | "go_to_line" | "go_to_selected" =>
    let value ← if action == "go_to_line" then ask id "Go to Line" "Line number" "1" else pure (some (trim (← selected id)))
    if let some value := value then
      let parts := value.splitOn ":" |>.toArray
      if let some row := parts[0]!.toNat? then
        let col := (parts[1]?.getD "1").toNat?.getD 1 - 1
        deselect id
        textCmd id #["mark","set","insert",s!"{max 1 row}.{col}"]; textCmd id #["see","insert"]; cmd #["focus",w.pane]
  | "mark_dialog" => bookmark id (truth a) (truth b)
  | "match_bracket" => matchBracket id (truth a)
  | "find_definition" => definition id (truth a)
  | "wrap" =>
    let wrap := if (← textCall id #["cget","-wrap"]) == "none" then "word" else "none"
    for pane in w.panes do cmd #[pane,"configure","-wrap",wrap]
    changePreferences {(← preferences.get) with wrapLines := wrap == "word"}
  | "toggle_status" =>
    let visible :=  !(truth (← tk #["winfo","ismapped",id++".status"]))
    if visible then cmd #["pack",id++".status","-side","bottom","-fill","x","-before",id++".frame"]
    else cmd #["pack","forget",id++".status"]
    changePreferences {(← preferences.get) with showStatus := visible}
  | "toggle_overtype" =>
    change id fun c => {c with overtype:=!c.overtype}
    textCmd id #["configure","-insertwidth",if w.overtype then "2" else "8"]
  | "change_font_size" =>
    let size := max 6 (min 48 (Int.ofNat w.font + a.toInt?.getD 1)).toNat
    change id fun c => {c with font:=size}
    for pane in w.panes do cmd #[pane,"configure","-font",← monoFont size]
    changePreferences {(← preferences.get) with fontSize := size}
  | "split_pane" => splitPane id
  | "close_pane" => closePane id
  | "switch_document" =>
    let all ← windows.get
    let offset := a.toInt?.getD 1
    let index := all.toList.findIdx (·.id == id)
    let next := all[((Int.ofNat index + offset + Int.ofNat all.size) % Int.ofNat all.size).toNat]!
    let target ← if offset == 0 then
      let prior ← previous.get
      pure ((all.find? (·.id == prior)).getD next)
      else pure next
    activateWindow target.id
  | "shell_command" =>
    -- Refuse before asking for a command that Local mode would refuse anyway (LIN-3).
    if ← localMode.get then throw localError
    if let some value ← ask id (if truth a then "Filter Selection" else "Execute Command") "Shell command" "" then
      if trim value != "" then startShell id value (truth a) false
  | "shell_line" => startShell id (← textCall id #["get","insert linestart","insert lineend"]) false true
  | "pollshell" => pollShell id
  | "cancel_operation" => cancelOperation id
  | "toggle_record" =>
    change id fun c => {c with recording:=!c.recording,recorded:=if c.recording then c.recorded else #[]}
  | "replay" =>
    if !w.recorded.isEmpty && !w.replaying then
      change id fun c => {c with recording:=false,replaying:=true,repeatLeft:=c.recorded.size}
      cmd #["after","1",← actionScript id #["macrostep","0"]]
  | "macrostep" =>
    if !w.replaying || w.repeatLeft == 0 then return
    let index := number a
    if index < w.recorded.size then cmd (#["editor",id] ++ w.recorded[index]!)
    change id fun c => {c with repeatLeft:=c.repeatLeft-1,replaying:=index+1 < c.recorded.size}
    if index+1 < w.recorded.size then cmd #["after","1",← actionScript id #["macrostep",toString (index+1)]]
  | "repeat_action" =>
    if w.lastAction.isEmpty then return
    if let some value ← ask id "Repeat Last Action" "Number of repetitions" "10" then
      let n := min 100000 (number value)
      change id fun c => {c with repeatLeft:=n,replaying:=n > 0}
      cmd #["after","1",← actionScript id #["repeatstep"]]
  | "repeatstep" =>
    if !w.replaying || w.repeatLeft == 0 then return
    cmd (#["editor",id] ++ w.lastAction)
    change id fun c => {c with repeatLeft:=c.repeatLeft-1,replaying:=c.repeatLeft > 1}
    if w.repeatLeft > 1 then cmd #["after","1",← actionScript id #["repeatstep"]]
  | "watch" =>
    try checkExternal id finally
      if ← widgetExists id then cmd #["after","1500",← actionScript id #["watch"]]
  | "activate_menu" => cmd #["tk_popup",id++".menu.file",← tk #["winfo","rootx",id],← tk #["winfo","rooty",id],"0"]
  | "shortcut_help" =>
    let help := join (shortcuts.toList.map fun (key,values) =>
      let label := keyLabel key
      label ++ "".pushn ' ' (24 - min 23 label.length) ++ shortcutDescription values)
    let target ← newWindow {text:="LeanEdit Keyboard Shortcuts\n\n"++(if onMac then "On macOS, Ctrl shortcuts also work with Command (Cmd).\n\n" else "")++help}
    change target fun c => {c with title:="Keyboard Shortcuts"}
    updateStatus target
  | "about" => alert id "About LeanEdit" s!"LeanEdit {appRelease}\nNEdit-style editor written in Lean 4.\nCompiled to C with lean -c, then to native code with leanc.\nTcl/Tk supplies the desktop widgets.\n\nLicense: MIT. Lean, Tcl/Tk and their libraries come with their own licenses, included with the app.\n\nStore page, proofs and certificate:\nhttps://veriapps.org/apps/leanedit\nSource:\nhttps://github.com/Beneficial-AI-Foundation/LeanEdit"
  | _ => throw <| IO.userError ("Unknown editor action: "++action)

initialize callbackTest : IO.Ref (Array String) ← IO.mkRef #[]
@[export editor_event] def onEvent (args : Array String) : IO Unit := do
  if args[0]?.getD "" == "__test" then callbackTest.set (args.extract 1 args.size); return
  if args.size < 2 then return
  let id ← if args[0]! == "__app" then
    let all ← windows.get
    let current ← active.get
    pure ((all.find? (·.id == current)).getD (all[0]?.getD default)).id
    else pure args[0]!
  let action := args[1]!
  if !(← windows.get).any (·.id == id) then return
  try
    let w ← getWindow id
    if action == "save" && w.replaying then throw <| IO.userError "Saving cannot be replayed by a macro. Use Save explicitly."
    let internal := ["limits_help","toggle_local","toggle_save_preferences","activate","window_menu","focus","status","modified","mouse","watch","pollshell","macrostep","repeatstep","toggle_record","replay","repeat_action","cancel_operation"]
    if !internal.contains action && !w.replaying then
      let event := args.extract 1 args.size
      let eventSize := event.foldl (fun n s => n + s.utf8ByteSize) 0
      withBudget eventSize maxMacroBytes (pure ())
      if w.recording then
        let used := w.recorded.foldl (fun n e => n + e.foldl (fun m s => m + s.utf8ByteSize) 0) 0
        if !(admitted (used+eventSize) maxMacroBytes && admitted (w.recorded.size+1) maxMacroEvents) then
          change id fun c => {c with recording:=false}
          throw <| IO.userError "Macro limit reached (256 events / 256 KiB). Recording stopped; action was not applied."
      change id fun c => {c with lastAction:=event,recorded:=if c.recording then c.recorded.push event else c.recorded}
    dispatch id action (args.extract 2 args.size)
    if (← windows.get).any (·.id == id) then updateStatus id
  catch e =>
    -- A failing step ends a running macro or Repeat: one message, not one per step (#35).
    let mut stopped := false
    try
      if (← getWindow id).replaying then
        change id fun c => {c with replaying:=false,repeatLeft:=0}
        stopped := true
    catch _ => pure ()
    try alert id "LeanEdit" (toString e ++ (if stopped then "\nThe macro or Repeat was stopped." else ""))
    catch _ => IO.eprintln "LeanEdit could not display an error."

initialize testsPassed : IO.Ref Nat ← IO.mkRef 0
def check (name : String) (condition : Bool) : IO Unit := do
  if !condition then throw <| IO.userError ("FAIL: "++name)
  testsPassed.modify (·+1)
  IO.println ("PASS: "++name)
def expectFailure (name : String) (action : IO Unit) : IO Unit := do
  let failed ← try action; pure false catch _ => pure true
  check name failed

/-- Create a symbolic link for a test; false where this account may not
    (symbolic links need Developer Mode or administrator rights on Windows). -/
def makeTestLink (target link : String) : IO Bool := do
  if onWindows then
    let (_,task) ← launchShellWithMode false s!"mklink \"{link}\" \"{target}\"" ""
    discard <| IO.ofExcept task.get
    (System.FilePath.mk link).pathExists
  else
    discard <| IO.Process.output {cmd:="/bin/ln",args:=#["-s",target,link]}
    return true

def shellOut (command : String) : IO String := do
  return trim (← IO.Process.output {cmd:="/bin/sh",args:=#["-c",command]}).stdout
def permissionsOf (path : String) : IO Nat := do
  return number (← tk #["expr",← tk #["file","attributes",path,"-permissions"]])

/-- Saving keeps what the user relies on besides the text (issues #21, #22, #23, #31,
    #32, #33, #42). POSIX only; checks that need a non-root account skip as root. -/
def saveMetadataTests (path : String) : IO Unit := do
  let root := (← shellOut "id -u") == "0"
  -- #23: a file with a second hard link is written in place, so both names change.
  let hard := path++"-hardlink"
  IO.FS.writeFile path "hard\n"
  discard <| IO.Process.output {cmd:="/bin/ln",args:=#[path,hard]}
  try
    discard <| saveDocument (← openDocument path) "Zhard\n" path
    check "save keeps hard links: the other name shows the new text" ((← IO.FS.readFile hard) == "Zhard\n")
  finally IO.FS.removeFile hard
  -- #42: writing through a symbolic link updates its target and keeps the link.
  let target := path++"-linktarget"
  let link := path++"-direct-link"
  IO.FS.writeFile target "old"
  discard <| IO.Process.output {cmd:="/bin/ln",args:=#["-s",target,link]}
  try
    atomicWrite link "new".toUTF8
    check "native writer follows a symbolic link" ((← IO.FS.readFile target) == "new" && (← tk #["file","type",link]) == "link")
  finally
    IO.FS.removeFile link; IO.FS.removeFile target
  -- #31: a new file gets the permissions the umask allows, like any other program.
  let fresh := path++"-new"
  let mask := (← shellOut "umask").foldl (fun n c => if c.isDigit then n*8 + (c.toNat - '0'.toNat) else n) 0
  discard <| saveDocument (← openDocument fresh) "new\n" fresh
  check "a new file follows the umask" ((← permissionsOf fresh) == 0o666 - (0o666 &&& mask))
  IO.FS.removeFile fresh
  -- #22, #32: extended attributes survive a save (where the tools to set them exist).
  let setter := if onMac then "/usr/bin/xattr -w user.leanedit keep" else "setfattr -n user.leanedit -v keep"
  let getter := if onMac then "/usr/bin/xattr -p user.leanedit" else "getfattr --only-values -n user.leanedit"
  IO.FS.writeFile path "attr\n"
  if (← IO.Process.output {cmd:="/bin/sh",args:=#["-c",setter++" \""++path++"\""]}).exitCode == 0 then
    discard <| saveDocument (← openDocument path) "attr kept\n" path
    check "extended attributes survive save" ((← shellOut (getter++" \""++path++"\"")) == "keep")
  else IO.println "SKIP: extended attributes (no xattr tool or file system support)"
  if root then IO.println "SKIP: read-only file and read-only folder (running as root)"
  else
    -- #21: a read-only file is not replaced behind the user's back.
    IO.FS.writeFile path "read only\n"
    discard <| IO.Process.output {cmd:="/bin/chmod",args:=#["444",path]}
    expectFailure "save refuses a read-only file" (discard <| saveDocument (← openDocument path) "Zread only\n" path)
    check "refused read-only save keeps the bytes" ((← IO.FS.readFile path) == "read only\n")
    discard <| IO.Process.output {cmd:="/bin/chmod",args:=#["644",path]}
    -- #33: a writable file in a folder the user cannot write is saved in place.
    let folder := path++"-rodir"
    IO.FS.createDirAll folder
    let inner := (System.FilePath.mk folder / "f.txt").toString
    IO.FS.writeFile inner "w\n"
    discard <| IO.Process.output {cmd:="/bin/chmod",args:=#["666",inner]}
    discard <| IO.Process.output {cmd:="/bin/chmod",args:=#["555",folder]}
    try
      discard <| saveDocument (← openDocument inner) "wx\n" inner
      check "a writable file in a read-only folder is saved" ((← IO.FS.readFile inner) == "wx\n")
    finally
      discard <| IO.Process.output {cmd:="/bin/chmod",args:=#["755",folder]}
      IO.FS.removeDirAll folder

def selfTests : IO Unit := do
  check "native entry point stays on the OS main thread" (← isMainThread)
  let worker ← IO.asTask (tkInit true) .dedicated
  let rejected := match worker.get with
    | .error e => (toString e).startsWith "LeanEdit must initialize"
    | .ok _ => false
  check "GUI initialization rejects worker threads before entering the GUI toolkit" rejected
  tkInit false
  check "native startup disables the interactive Wish console path" (← startupConfigured)
  check "native interpreter is noninteractive" ((← tk #["set","tcl_interactive"]) == "0")
  check "native interpreter has no Tcl command-line arguments" ((← tk #["set","argc"]) == "0" && (← tk #["set","argv"]) == "")
  let sample := "α😀漢字\n\"quotes\" {braces} [not a command] $variable ; back\\slash\u0000end"
  check "Tcl string round trip, Unicode and embedded NUL" ((← tk #["set","sample",sample]) == sample)
  let values := #["",sample,"a b","\n"]
  check "Tcl list quoting is lossless" ((← words (← tk (#["list"]++values))) == values)
  cmd (#["editor","__test"]++values)
  check "C callback invokes compiled Lean with exact arguments" ((← callbackTest.get) == values)
  script keyHandlerScript
  for character in ["l", "a", "1", " ", "\"", "'", "{", "}", "[", "]", "$", ";", "\\", "α", "😀", "[set injected 1]"] do
    callbackTest.set #[]
    let binding ← tk #["list","::editorKey","__test",character,"0"]
    let status ← tk #["catch",binding]
    check ("key handler inserts literal " ++ reprStr character)
      (status == "3" && (← callbackTest.get) == #["insert_text",character])
  for (character,state) in [("","0"),("x","4"),("x","8"),("x","12")] do
    callbackTest.set #[]
    let binding ← tk #["list","::editorKey","__test",character,state]
    let status ← tk #["catch",binding]
    check "key handler leaves non-text and shortcut events alone"
      (status == "0" && (← callbackTest.get).isEmpty)
  check "typed text cannot execute Tcl commands" ((← tk #["info","exists","injected"]) == "0")
  check "Local mode is enabled at startup" (← localMode.get)
  let touched ← IO.mkRef false
  expectFailure "budget rejects before executing its body" (withBudget 9 8 (touched.set true))
  check "budget rejection has no side effects" (!(← touched.get))
  withBudget 8 8 (touched.set true)
  check "budget accepts its exact boundary" (← touched.get)
  touched.set false
  expectFailure "Local mode rejects export before its body" (withExport true (touched.set true))
  check "export rejection has no side effects" (!(← touched.get))
  expectFailure "Local mode rejects shell launch" (discard <| launchShell "exit 99" "secret")
  expectFailure "Local mode rejects Print before looking up a window" (printText "no-window")
  check "Local mode rejects network volumes" (!fileAllowed true false true 1)
  check "file policy rejects non-regular inputs" (!fileAllowed false true false 0)
  check "file policy accepts exact file limit" (fileAllowed true true true maxFileBytes)
  check "file policy rejects one byte over limit" (!fileAllowed false true true (maxFileBytes+1))
  -- Headless Tcl has no clipboard; this stub verifies the real wrapper never
  -- reaches an external command in Local mode. No system clipboard is used.
  script "set ::clipboardCalls 0; proc clipboard {args} {incr ::clipboardCalls}; set ::selectionCalls 0; proc selection {args} {incr ::selectionCalls}"
  initializePolicy
  check "Tk send is removed, so other X clients cannot run Tcl here (#30)" ((← tk #["info","commands","send"]) == "")
  check "no shortcut inserts NUL or a carriage return (#37, #44)"
    (shortcuts.all fun (_,args) => args != #["insert_text","\u0000"] && args != #["insert_text","\r"])
  check "inserted CRLF and CR become LF (#37)" (plainNewlines "a\r\nb\rc\n" == "a\nb\nc\n")
  let (printHandle,printPath) ← IO.FS.createTempFile
  printHandle.flush
  printFiles.modify (·.push printPath.toString)
  removePrintFiles
  check "print previews are deleted at quit (#39)" (!(← printPath.pathExists) && (← printFiles.get).isEmpty)
  check "Match Bracket goes back from a closing quote (#28)"
    (delimiter "say \"hi\" x" 7 == some 4 && delimiter "say \"hi\" x" 4 == some 7)
  let home := (← IO.getEnv (if onWindows then "USERPROFILE" else "HOME")).getD ""
  check "Open Selected expands ~ (#34)" ((← expandHome "~/notes.txt") == home ++ "/notes.txt" && (← expandHome "a~b") == "a~b")
  cmd #["clipboard","clear"]
  cmd #["clipboard","append","--","secret α😀\u0000"]
  check "Tcl clipboard routes text into private memory" ((← privateClipboard.get) == "secret α😀\u0000")
  check "Tcl clipboard get reads the private buffer" ((← tk #["clipboard","get"]) == "secret α😀\u0000")
  check "private Tcl clipboard never reached OS implementation" ((← tk #["set","::clipboardCalls"]) == "0")
  check "Tk selection paste also uses private clipboard" ((← tk #["selection","get","-selection","CLIPBOARD"]) == "secret α😀\u0000")
  cmd #["selection","own","."]
  check "Local selection never reached OS implementation" ((← tk #["set","::selectionCalls"]) == "0")
  cmd #["clipboard","clear"]
  check "private clipboard clear removes app buffer" ((← privateClipboard.get) == "")
  let deleted ← IO.mkRef false
  copyOrCutWithMode true "copy value" false (deleted.set true)
  check "copy never deletes selection" (!(← deleted.get))
  copyOrCutWithMode true "cut value" true (do
    check "cut stores private text before deletion" ((← privateClipboard.get) == "cut value")
    deleted.set true)
  check "cut executes selection deletion" (← deleted.get)
  check "Lean and Tcl share one private clipboard" ((← tk #["clipboard","get"]) == "cut value")
  expectFailure "unsupported Tcl clipboard types are rejected" (cmd #["clipboard","append","-type","IMAGE","data"])
  check "rejected clipboard request preserves buffer" ((← privateClipboard.get) == "cut value")
  check "default preference persistence is ON" (({} : Preferences).saveFile)
  for saveFile in [true,false] do
    for wrapLines in [true,false] do
      let prefs : Preferences := {saveFile,wrapLines,showStatus:=false,fontSize:=48}
      check "preference settings round-trip" ((decodePreferences (encodePreferences prefs)).toOption == some prefs)
  check "corrupt preference input is rejected" ((decodePreferences "not settings".toUTF8).toOption.isNone)
  check "preference payload gate rejects document content" (!preferencesPayloadAllowed "secret document".toUTF8)
  check "preference payload gate accepts canonical settings" (preferencesPayloadAllowed (encodePreferences {}))
  check "preference filename gate rejects arbitrary targets" (!preferencesPathAllowed "/tmp/document" "/Users/example")
  let writes ← IO.mkRef (#[] : Array ByteArray)
  persistPreferencesWith false {} (fun bytes => writes.modify (·.push bytes))
  check "OFF prevents preference-writer execution" ((← writes.get).isEmpty)
  persistPreferencesWith true {saveFile:=false} (fun bytes => writes.modify (·.push bytes))
  check "ON-to-OFF serializes the OFF choice once" ((decodePreferences (← writes.get)[0]!).toOption.map (·.saveFile) == some false)
  persistPreferencesWith false {fontSize:=48} (fun bytes => writes.modify (·.push bytes))
  check "OFF suppresses later preference changes" ((← writes.get).size == 1)
  expectFailure "other file-write purposes reject without effects" (withWritePermission .other true true (deleted.set false))
  check "rejected file permission leaves effect untouched" (← deleted.get)
  check "Tcl budget counts UTF-8 bytes, including NUL" ((← tk #["::leanedit::byteLength","α😀\u0000"]) == "7")
  check "dialog input limit rejects oversize values" (!(truth (← tk #["::leanedit::entryAllowed",String.ofList (List.replicate 65537 'x')])))

  for name in ← words (← tkEval (include_str "../TCL/resource_guard_tests.tcl")) do check name true
  expectFailure "Tcl errors cross FFI safely" (cmd #["not_an_editor_command"])
  check "nested delimiter forward" (delimiter "a(b(c)d)e" 1 == some 7)
  check "nested delimiter backward" (delimiter "a(b(c)d)e" 7 == some 1)
  check "unmatched delimiter" (delimiter "(a" 0 == none)
  check "quoted delimiter" (delimiter "\"hello\"" 0 == some 6)
  check "word navigation" (wordBoundary "one two" 7 == 4 && wordBoundary "one two" 0 true == 4)
  check "Unicode word navigation" (wordBoundary "αβ 猫犬" 5 == 3 && wordBoundary "αβ 猫犬" 0 true == 3)
  check "indent multiline" (indentText "a\n b" 2 == "  a\n   b")
  check "unindent spaces and tabs" (indentText "    a\n\tb\n c" (-4) == "a\nb\nc")
  check "fill paragraph" (fillText "  first  second\n  third" == "  first second third")
  let page := printPage "\nfirst\u0000<b>&\""
  let has := fun (part : String) => (page.splitOn part).length > 1
  check "print keeps a leading blank line" (has "<pre>\n\nfirst")
  check "print shows NUL as a visible symbol" (has "first␀" && !page.any (· == '\u0000'))
  check "print escapes HTML" (has "&lt;b&gt;&amp;&quot;</pre>")
  check "print wraps lines without spaces" (has "overflow-wrap:anywhere")
  check "zero indentation preserves tabs and blank lines" (indentText "\tx\n  y\n\n" 0 == "\tx\n  y\n\n")
  check "indent and unindent restores mixed Unicode lines" (indentText (indentText "\tα\n  猫\n\n" 4) (-4) == "\tα\n  猫\n\n")
  check "word navigation clamps out-of-range offsets"
    (wordBoundary "one two" 100 true == 7 && wordBoundary "one two" 100 false == 4)
  check "word navigation handles empty text" (wordBoundary "" 100 true == 0 && wordBoundary "" 100 false == 0)
  check "word navigation includes punctuation and Unicode"
    (wordBoundary "αβ, 猫犬!" 0 true == 4 && wordBoundary "αβ, 猫犬!" 7 false == 4)

  for raw in ["plain","line\n","a\r\nb","a\rb","\uFEFFα\r\nβ","a\r\nb\nc\rd",""] do
    let doc ← decodeDocument "" (some raw.toUTF8)
    check "unchanged file keeps its exact bytes" (encodeDocument doc doc.text == raw.toUTF8)
  let bom ← decodeDocument "" (some "\uFEFFa\r\nb".toUTF8)
  check "edited file retains BOM and CRLF" (encodeDocument bom "c\nd" == "\uFEFFc\r\nd".toUTF8)
  expectFailure "invalid UTF-8 rejected" (discard <| decodeDocument "" (some (ByteArray.mk #[255,254])))
  expectFailure "invalid UTF-8 after BOM rejected" (discard <| decodeDocument "" (some (ByteArray.mk #[239,187,191,255])))
  let normalized ← decodeDocument "" (some "a\r\nb".toUTF8)
  let reloaded ← decodeDocument "" (some (encodeDocument normalized normalized.text))
  check "unchanged reload preserves decoded text, bytes and settings"
    (reloaded.text == normalized.text && reloaded.original == normalized.original &&
     reloaded.bom == normalized.bom && reloaded.newline == normalized.newline)
  let leadingMarker ← decodeDocument "" (some (encodeDocument {} "\uFEFFx"))
  check "leading BOM illustrates why arbitrary text save/load needs preconditions" (leadingMarker.text == "x")

  let (handle,temp) ← IO.FS.createTempFile
  handle.flush
  let path := temp.toString
  try
    IO.FS.writeFile path "original\r\n"
    let doc ← openDocument path
    check "open normalizes newlines in memory" (doc.text == "original\n")
    let saved ← saveDocument doc "changed\n" path
    check "atomic save writes preserved newline format" ((← IO.FS.readFile path) == "changed\r\n")
    IO.FS.writeFile path "external edit"
    expectFailure "external change blocks save" (discard <| saveDocument saved "my edit" path)
    check "conflict leaves external bytes untouched" ((← IO.FS.readFile path) == "external edit")
    let saved ← saveDocument saved "forced" path true
    check "explicit overwrite saves" ((← IO.FS.readFile path) == "forced")
    IO.FS.removeFile path
    expectFailure "deleted destination requires confirmation" (discard <| saveDocument saved "again" path)
    let fresh ← openDocument path
    check "new document is empty" (fresh.original.isNone && fresh.text == "")
    discard <| saveDocument fresh "new file" path
    expectFailure "Save As collision blocked" (discard <| saveDocument {} "other" path)
    expectFailure "invalid destination does not damage original" (atomicWrite (path++"/missing") "bad".toUTF8)
    check "failed save preserves bytes" ((← IO.FS.readFile path) == "new file")
    -- The staging file (hidden, or visible where hidden names are refused) never outlives a save.
    let folder := path++"-folder"
    IO.FS.createDirAll folder
    try
      let inside := (System.FilePath.mk folder / "note.txt").toString
      discard <| saveDocument (← openDocument inside) "first" inside
      let again ← openDocument inside
      discard <| saveDocument again "second" inside
      let names := (← System.FilePath.readDir folder).map (·.fileName)
      check "save leaves only the saved file in its folder" (names == #["note.txt"] && (← IO.FS.readFile inside) == "second")
    finally
      try IO.FS.removeDirAll folder catch _ => pure ()
    let link := path++"-symlink"
    if ← makeTestLink path link then
      try
        let doc ← openDocument link
        discard <| saveDocument doc "through link" link
        check "symlink save changes target" ((← IO.FS.readFile path) == "through link")
        check "symlink survives save" ((← tk #["file","type",link]) == "link")
      finally IO.FS.removeFile link
    else IO.println "SKIP: symlink save (this Windows account may not create symbolic links)"
    if onWindows then
      -- Windows has attributes and ACLs instead of mode bits; ReplaceFileW keeps both.
      cmd #["file","attributes",path,"-hidden","1"]
      let doc ← openDocument path
      discard <| saveDocument doc "attributes kept" path
      check "file attributes survive save" ((← tk #["file","attributes",path,"-hidden"]) == "1" && (← IO.FS.readFile path) == "attributes kept")
      cmd #["file","attributes",path,"-hidden","0"]
    else
      discard <| IO.Process.output {cmd:="/bin/chmod",args:=#["640",path]}
      let doc ← openDocument path
      discard <| saveDocument doc "mode kept" path
      check "file permissions survive save" ((← tk #["expr",← tk #["file","attributes",path,"-permissions"]]) == "416")
      saveMetadataTests path
    cmd #["set","::oversizeFile",path]
    script "set fd [open $::oversizeFile r+]; chan truncate $fd 16777217; close $fd"
    expectFailure "oversized sparse file is rejected before decoding" (discard <| openDocument path)
    check "oversize read does not alter the file" ((← tk #["file","size",path]) == "16777217")
    let link := path++"-large-link"
    if ← makeTestLink path link then
      try expectFailure "oversized file through symlink is rejected" (discard <| openDocument link)
      finally IO.FS.removeFile link
    else IO.println "SKIP: oversized file through symlink (this Windows account may not create symbolic links)"
    script "set fd [open $::oversizeFile r+]; chan truncate $fd 8388609; close $fd"
    expectFailure "decoded text over 8 MiB is rejected" (discard <| openDocument path)
    for seed in ([{}, {bom:=true,newline:="\r\n"}, {newline:="\r"}] : List Document) do
      for value in ["edited α😀\nsecond line\n", "single line", "", "nul\u0000value"] do
        let saved ← saveDocument seed value path true
        let loaded ← openDocument path
        check "successful edited save reloads exact complete document"
          (loaded.text == value && loaded.text == saved.text && loaded.path == saved.path &&
           loaded.original == saved.original && loaded.bom == saved.bom && loaded.newline == saved.newline)
    IO.FS.writeFile path "preserved"
    expectFailure "lossy leading BOM save is rejected" (discard <| saveDocument {} "\uFEFFx" path true)
    expectFailure "lossy carriage-return save is rejected" (discard <| saveDocument {} "a\rb" path true)
    check "lossy saves preserve existing disk bytes" ((← IO.FS.readFile path) == "preserved")
    expectFailure "native writer rejects missing Save authorization" (atomicWriteNative path "bad".toUTF8 true 0 false true)
    expectFailure "native writer rejects disabled preferences" (atomicWriteNative path "bad".toUTF8 true 1 true false)
    expectFailure "native writer rejects unknown write kind" (atomicWriteNative path "bad".toUTF8 true 2 true true)
    expectFailure "native preferences writer cannot target a document" (atomicWriteNative path (encodePreferences {}) true 1 false true)
    check "native rejected writes preserve disk bytes" ((← IO.FS.readFile path) == "preserved")
    IO.FS.writeFile path "small"
    expectFailure "bounded reader rejects even when caller requests a smaller cap" (discard <| readFileNative path 4 true)
    check "bounded reader accepts exact size" ((← readFileNative path 5 true) == some "small".toUTF8)
    expectFailure "embedded NUL in filename is rejected" (discard <| readOptional (path++"\u0000suffix"))
    expectFailure "directory is rejected as a document" (discard <| readOptional (temp.parent.getD ".").toString)
    if onWindows then
      -- Windows has no FIFOs in the file system; a console device is its special file.
      expectFailure "console device is rejected without waiting for input" (discard <| readOptional "CONIN$")
    else
      let fifo := path++"-fifo"
      discard <| IO.Process.output {cmd:="/usr/bin/mkfifo",args:=#[fifo]}
      try expectFailure "FIFO is rejected without waiting for a writer" (discard <| readOptional fifo)
      finally IO.FS.removeFile fifo

  finally
    if ← temp.pathExists then IO.FS.removeFile temp
  localMode.set false
  -- The same shell checks, written for cmd.exe on Windows.
  let large := if onWindows then String.join (List.replicate 2000 (String.ofList (List.replicate 99 'x') ++ "\n"))
    else String.ofList (List.replicate 200000 'x')
  let (_,task) ← launchShell (if onWindows then "findstr \"^\" & (<nul set /p \"=error\") 1>&2 & exit 0" else "cat; printf error >&2") large
  let out ← IO.ofExcept task.get
  check "async shell drains large input and both output streams" (out.stdout == large && out.stderr == "error" && out.exitCode == 0)
  let started ← IO.monoMsNow
  let (child,task) ← launchShell (if onWindows then "ping -n 21 127.0.0.1 >nul" else "sleep 20") ""
  stopShell child
  discard <| IO.ofExcept task.get
  check "shell cancellation reaps process group" ((← IO.hasFinished task) && (!onWindows || (← IO.monoMsNow) - started < 10000))
  let (_,task) ← launchShell (if onWindows then "(<nul set /p \"=failure\") 1>&2 & exit 7" else "printf failure >&2; exit 7") ""
  let out ← IO.ofExcept task.get
  check "shell captures failure status" (out.exitCode == 7 && out.stderr == "failure")
  let (_,overflow) ← launchShell (if onWindows then "for /L %i in (0,0,1) do @echo x" else "yes x") ""
  expectFailure "unbounded shell output is stopped at the stream limit" (discard <| IO.ofExcept overflow.get)
  check "oversized shell task is reaped" (← IO.hasFinished overflow)
  expectFailure "Local mode cannot be re-enabled after exporting" (setLocalMode true)
  check "status bar names the line ending and BOM"
    (formatLabel {newline:="\r\n",bom:=true} == "UTF-8 with BOM    |    CRLF" && formatLabel {} == "UTF-8    |    LF"
      && formatLabel {newline:="\r"} == "UTF-8    |    CR")
  check "save conflict names its case"
    (conflictKind "/d/a.txt" "/d/b.txt" none (some ByteArray.empty) == "exists"
      && conflictKind "/d/a.txt" "/d/a.txt" (some ByteArray.empty) none == "deleted"
      && conflictKind "/d/a.txt" "/d/a.txt" none (some ByteArray.empty) == "created"
      && conflictKind "/d/a.txt" "/d/a.txt" (some ByteArray.empty) (some "x".toUTF8) == "changed")
  check "every keyboard shortcut has a menu-style description"
    (shortcuts.all fun (_,args) => !(shortcutDescription args).startsWith "(")
  check "shortcut list uses the menu wording for Redo and Save As"
    (shortcutDescription #["undo","1"] == "Edit > Redo" && shortcutDescription #["save","1"] == "File > Save As…"
      && keyLabel "Control-Shift-S" == "Shift+Ctrl+S")
  -- Work areas of 1280x800, 1024x768, 1366x768 and 1920x1080 screens with a taskbar, and a
  -- frame of 16x60 pixels, as on Windows 11 at 100 % scale (a 950x600 window was 966x659).
  check "new windows on Windows keep the title bar and status bar inside the work area"
    ([(1280,752),(1024,720),(1366,728),(1920,1032)].all fun (width,height) =>
      (List.range maxWindows).all fun count =>
        let (h,x,y) := windowsPlacement width height 16 60 count
        decide (y + 60 + h ≤ height ∧ x + 950 + 16 ≤ width ∧ 300 ≤ h))
  check "new windows on Windows cascade and keep 700 pixels where the screen has room"
    ((List.range maxWindows).map (fun count => windowsPlacement 1280 752 16 60 count)
        == [(572,30,30),(572,60,60),(572,90,90),(572,120,120)]
      && windowsPlacement 1920 1032 16 60 0 == (700,30,30) && windowsPlacement 1024 720 16 60 3 == (540,58,120))
  IO.println s!"{← testsPassed.get} native Lean tests passed."

/-- True when this process's stdout is /dev/null (checked by a child that inherits it).
On Windows the question does not arise: the redirect is in macOS Tk only. -/
def stdoutIsNull : IO Bool := do
  if onWindows then return false
  let child ← IO.Process.spawn
    {cmd:="/bin/sh",args:=#["-c","[ /dev/fd/1 -ef /dev/null ]"],stdin:=.null,stdout:=.inherit,stderr:=.null}
  return (← child.wait) == 0

def containsText (s part : String) : Bool := (s.splitOn part).length > 1

/-- Editing behaviour fixed in 1.4.2 (#19 #20 #25 #27 #35 #38 #40 #43 #45 #47 #48). -/
def behaviourTests (id : String) : IO Unit := do
  install id {text:="one\ntwo\nNEXT LINE"}
  textCmd id #["tag","add","sel","1.0","3.0"]
  transform id "fill_paragraph"
  check "GUI Fill Paragraph keeps the line after a whole-line selection (#19)" ((← contents id) == "one two\nNEXT LINE")
  install id {text:="one\ntwo\n"}
  dispatch id "select_all" #[]
  transform id "shift_indent" "4"
  transform id "shift_indent" "4"
  check "GUI repeated Shift Right moves the whole selected block (#47)" ((← contents id) == "        one\n        two\n")
  install id {text:="abcdef\na\nabcdef"}
  textCmd id #["mark","set","insert","1.3"]
  change id fun w => {w with anchor:="1.3"}
  selectTo id "3.5" true
  check "GUI rectangular selection keeps short rows (#25)" ((← selected id) == "de\n\nde")
  deselect id
  check "GUI undo keeps 100 steps (#45)" ((← textCall id #["cget","-maxundo"]) == "100")
  install id {text:=String.join (List.replicate 10001 "a\n")}
  change id fun w => {w with query:="a",replacement:="b"}
  let limit ← tryCatch (do replaceMatches id true; pure "") (fun e => pure (toString e))
  check "GUI Replace All names its 10,000-match limit and changes nothing (#27)"
    (containsText limit "10,000" && (← contents id) == String.join (List.replicate 10001 "a\n"))
  install id {}
  script "proc tk_messageBox {args} {incr ::boxes; return no}"
  cmd #["set","::boxes","0"]
  let (handle,temp) ← IO.FS.createTempFile
  handle.putStr "on disk"; handle.flush
  discard <| openFile id temp.toString
  reload id
  check "GUI Revert without unsaved changes asks nothing (#20)" ((← tk #["set","::boxes"]) == "0" && (← contents id) == "on disk")
  IO.FS.removeFile temp
  checkExternal id
  check "GUI a deleted file shows a notice bar, not a dialog (#38)"
    ((← widgetExists (id++".notice")) && (← tk #["set","::boxes"]) == "0")
  check "GUI notice text wraps with the window (#48)" ((← tk #["bind",id++".notice.text","<Configure>"]) != "")
  clearNotice id
  let folder := (temp.parent.getD ".").toString
  let opened ← tryCatch (do discard <| openFile id folder; pure "") (fun e => pure (toString e))
  check "GUI open errors name the file and the reason (#43)" (opened.startsWith folder && (onWindows || containsText opened "not a regular file"))
  install id {}
  change id fun w => {w with replaying:=true,repeatLeft:=5}
  onEvent #[id,"save"]
  let w ← getWindow id
  check "GUI a failing step stops Repeat with one message (#35)" (!w.replaying && w.repeatLeft == 0 && (← tk #["set","::boxes"]) == "1")
  let others ← (List.range (maxWindows - (← windows.get).size)).mapM fun _ => newWindow
  let shell ← tryCatch (do startShell id "true" false false; pure "") (fun e => pure (toString e))
  check "GUI Execute Command refuses before running when 4 windows are open (#40)"
    (containsText shell "4 windows" && (← getWindow id).job.isNone)
  let extra ← tryCatch (do discard <| newWindow; pure "") (fun e => pure (toString e))
  check "GUI the window limit has its own message (#43)" (containsText extra "at most 4 windows")
  for other in others do closeWindow other
  script "proc tk_messageBox {args} {error $args}"

def guiTests : IO Unit := do
  check "GUI starts on the OS main thread" (← isMainThread)
  let stdoutWasNull ← stdoutIsNull
  enableGuiTestMode
  tkInit true
  -- With stdin at /dev/null, macOS Tk redirects stdout; test mode must undo that.
  check "GUI startup keeps test output visible" ((← stdoutIsNull) == stdoutWasNull)
  preferences.set {saveFile:=false}
  initializePolicy
  cmd #["wm","withdraw","."]
  let id ← newWindow
  check "GUI editor font uses the chosen monospace family"
    ((← tk #["font","actual",← tk #[(← getWindow id).pane,"cget","-font"],"-family"]) == (← monoFamily))
  let ownSize ← tk #["wm","geometry",id]
  let statusVisible : String → IO Bool := fun size => do
    cmd #["wm","geometry",id,size]; cmd #["update"]
    let height := number (← tk #["winfo","height",id++".status"])
    let full := number (← tk #["winfo","reqheight",id++".status"])
    let bottom := number (← tk #["winfo","y",id++".status"]) + height
    return truth (← tk #["winfo","ismapped",id++".status"]) && height >= full && bottom <= number (← tk #["winfo","height",id])
  check "GUI status bar stays visible in a small window" ((← statusVisible "640x420") && (← statusVisible "500x300"))
  dispatch id "toggle_status" #[]; dispatch id "toggle_status" #[]
  check "GUI Show / Hide Status keeps the status bar visible in a small window"
    ((← statusVisible "500x300") && (← tk #["pack","slaves",id]) == s!"{id}.status {id}.frame")
  cmd #["wm","geometry",id,ownSize]; cmd #["update"]
  -- The Windows geometry of a new window, computed on every system, keeps it on the screen.
  let geometry ← newWindowGeometry (windowsOnly := false)
  let place := ((geometry.splitOn "x").getD 1 "").splitOn "+"
  let (height, y) := (number (place.getD 0 ""), number (place.getD 2 ""))
  let frame := number (← tk #["winfo","pixels",".","45p"])
  check "GUI the Windows geometry of a new window keeps it on the screen"
    (geometry.startsWith "950x" && place.length == 3 &&
      decide (300 ≤ height ∧ height ≤ 700 ∧ y + frame + height ≤ number (← tk #["winfo","screenheight","."])))
  -- Modal dialogs become failures in the automated GUI suite.
  script "rename tk_messageBox original_messageBox; proc tk_messageBox {args} {error $args}"
  let shows := fun (text part : String) => (text.splitOn part).length > 1
  check "GUI Shell and Print are greyed out in Local mode"
    ((← tk #[id++".menu.shell","entrycget","Execute Command…","-state"]) == "disabled" &&
     (← tk #[id++".menu.file","entrycget","Print…","-state"]) == "disabled" &&
     (← tk #[id++".menu.shell","entrycget","Cancel","-state"]) == "normal")
  let other ← newWindow
  script "proc tk_messageBox {args} {return yes}"
  cmd #["set","::leanedit::localChoice","0"]; dispatch id "toggle_local" #[]
  check "GUI turning Local mode off enables Shell and Print in every window"
    ((← tk #[other++".menu.shell","entrycget","Execute Command…","-state"]) == "normal" &&
     (← tk #[other++".menu.file","entrycget","Print…","-state"]) == "normal")
  cmd #["set","::leanedit::localChoice","1"]; dispatch id "toggle_local" #[]
  check "GUI turning Local mode on greys them again"
    ((← tk #[other++".menu.shell","entrycget","Execute Command…","-state"]) == "disabled")
  script "proc tk_messageBox {args} {error $args}"
  closeWindow other
  -- The keyboard goes back to the text after a dialog closes (lost on Windows otherwise).
  let textPane := (← getWindow id).pane
  let status := id++".status"
  let focusAfter : String → IO Unit → IO String := fun start action => do
    cmd #["focus","-force",start]; cmd #["update"]
    action; cmd #["update"]
    tk #["focus"]
  check "GUI after a dialog the keyboard goes back to the widget that had it"
    ((← focusAfter textPane (returnKeyboard id status (windowsOnly := false))) == status)
  check "GUI after a dialog the keyboard goes to the text if that widget is gone"
    ((← focusAfter status (returnKeyboard id (id++".gone") (windowsOnly := false))) == textPane)
  check "GUI after a dialog the keyboard goes to the text if the window itself had it"
    ((← focusAfter status (returnKeyboard id id (windowsOnly := false))) == textPane)
  check "GUI after a dialog the keyboard goes to the text if no widget had it"
    ((← focusAfter status (returnKeyboard id "" (windowsOnly := false))) == textPane)
  cmd #["grab","set",status]
  let held ← focusAfter status (returnKeyboard id textPane (windowsOnly := false))
  cmd #["grab","release",status]
  check "GUI the keyboard stays put while another dialog holds the grab" (held == status)
  check "GUI the keyboard is left alone when the window is gone"
    ((← focusAfter status (returnKeyboard (id++"999") textPane (windowsOnly := false))) == status)
  if onWindows then
    -- The real dialogs, opened with the keyboard in the text and closed by a timer
    -- (the message box with its OK button, the others as Escape closes them).
    let closeLater := fun (dialog : String) => cmd #["after","300","catch {destroy "++dialog++"}"]
    let opened : IO Unit → IO String := fun action => do
      cmd #["focus","-force",textPane]; cmd #["update"]
      action; cmd #["update"]
      tk #["focus"]
    script ("proc tk_messageBox {args} {after 300 {catch {" ++ id ++ ".__tk__messagebox.ok invoke}}; original_messageBox {*}$args}")
    check "GUI Windows: the keyboard is back in the text after a message box"
      ((← opened (alert id "Test" "Closed by the test.")) == textPane)
    script "proc tk_messageBox {args} {error $args}"
    check "GUI Windows: the keyboard is back in the text after a prompt"
      ((← opened (do closeLater (id++".prompt"); discard <| ask id "Test" "Closed by the test." "")) == textPane)
    check "GUI Windows: the keyboard is back in the text after a question"
      ((← opened (do closeLater (id++".choice"); discard <| choose id "Test" "Closed by the test." [("Cancel","cancel")])) == textPane)
  dispatch id "shortcut_help" #[]
  let help := (← windows.get).back!.id
  check "GUI Keyboard Shortcuts keeps its title" ((← tk #["wm","title",help]) == "Keyboard Shortcuts — LeanEdit")
  check "GUI Keyboard Shortcuts uses menu names" (shows (← contents help) "Edit > Redo")
  closeWindow help
  let (handle,watched) ← IO.FS.createTempFile
  handle.putStr "on disk\n"; handle.flush
  install id (← openDocument watched.toString)
  IO.FS.withFile watched .append fun h => h.putStr "external\n"
  checkExternal id
  cmd #["update"]
  check "GUI a file changed on disk shows a bar, not a dialog" (← widgetExists (id++".notice"))
  check "GUI the bar leaves the status bar visible in a small window" (← statusVisible "640x420")
  cmd #[id++".notice.keep","invoke"]
  check "GUI Keep My Version closes the bar and keeps the text" (!(← widgetExists (id++".notice")) && (← contents id) == "on disk\n")
  cmd #["wm","geometry",id,ownSize]; cmd #["update"]
  install id {}
  IO.FS.removeFile watched
  script "set ::editorTestErrors {}; proc bgerror {message} {lappend ::editorTestErrors $message}"
  install id {text:="kept"}
  expectFailure "GUI refuses a document with NUL instead of cutting it (#16)" (install id {text:="key\u0000value"})
  check "GUI refused NUL document leaves the window unchanged" ((← contents id) == "kept")
  install id {}
  insertText id "one\r\ntwo\rthree"
  check "GUI pasted or typed carriage returns become LF (#37)" ((← contents id) == "one\ntwo\nthree")
  install id {text:="private text"}
  dispatch id "select_all" #[]
  clipboard id "copy"
  check "GUI Local copy uses private clipboard" ((← privateClipboard.get) == "private text")
  check "GUI Tk clipboard reads private content" ((← tk #["clipboard","get"]) == "private text")
  check "GUI selection paste reads private content" ((← tk #["selection","get","-selection","CLIPBOARD"]) == "private text")
  install id {}
  clipboard id "paste"
  check "GUI private paste restores local content" ((← contents id) == "private text")
  expectFailure "GUI Local mode refuses Execute Command before asking" (dispatch id "shell_command" #["0"])
  check "GUI refused Execute Command opened no prompt" !(← widgetExists (id++".prompt"))
  behaviourTests id
  cmd #["set","::leanedit::textLimit","8"]
  install id {text:="12345678"}
  expectFailure "GUI widget proxy rejects growing past text budget" (textCmd id #["insert","end","x"])
  check "GUI rejected insert preserves text" ((← contents id) == "12345678")
  expectFailure "GUI sentinel newline cannot bypass the budget" (textCmd id #["replace","end-1c","end","x"])
  check "GUI rejected sentinel replacement preserves text" ((← contents id) == "12345678")
  textCmd id #["replace","1.0","end","ok"]
  check "GUI shrinking replacement remains allowed" ((← contents id) == "ok")
  expectFailure "GUI abbreviated insertion cannot bypass budget" (textCmd id #["ins","end","1234567"])
  cmd #["set","::leanedit::textLimit",toString maxTextBytes]
  cmd #["set","::leanedit::savePreferences",preferenceBit (← preferences.get).saveFile]
  let second ← newWindow
  let third ← newWindow
  let fourth ← newWindow
  expectFailure "GUI document count is bounded before creation" (discard <| newWindow)
  check "GUI rejected window leaves registry unchanged" ((← windows.get).size == maxWindows)
  for extra in #[second,third,fourth] do closeWindow extra
  splitPane id
  expectFailure "GUI pane count is bounded before creation" (splitPane id)
  closePane id
  install id {}
  setLocalMode false
  cmd #["update"]
  cmd #["focus","-force",(← getWindow id).pane]
  cmd #["update"]
  for key in ["l","space","braceleft"] do
    cmd #["event","generate",(← getWindow id).pane,"<KeyPress>","-keysym",key]
  cmd #["update"]
  check "GUI real key bindings insert letters, spaces and braces once" ((← contents id) == "l {")
  check "GUI typing raises no Tcl background error" ((← tk #["set","::editorTestErrors"]) == "")
  install id {}
  insertText id "α😀 one\nshort\nlast"
  check "GUI Unicode text insertion" ((← contents id) == "α😀 one\nshort\nlast")
  dispatch id "select_all" #[]
  check "GUI selection" ((← selected id) == (← contents id))
  dispatch id "clipboard" #["copy"]
  check "GUI clipboard" ((← tk #["clipboard","get"]) == (← contents id))
  install id {text:="one two one\nshort\nlast"}
  change id fun w => {w with query:="one",replacement:="three"}
  search id
  check "GUI find first" ((← selected id) == "one" && (← textCall id #["index","sel.first"]) == "1.0")
  search id
  check "GUI find next" ((← textCall id #["index","sel.first"]) == "1.8")
  search id
  check "GUI search wraps" ((← textCall id #["index","sel.first"]) == "1.0")
  replaceMatches id true
  check "GUI replace all" ((← contents id) == "three two three\nshort\nlast")
  dispatch id "undo" #["0"]
  check "GUI replace all is one undo" ((← contents id) == "one two one\nshort\nlast")
  splitPane id
  check "GUI split shares document" ((← contents id) == "one two one\nshort\nlast")
  textCmd id #["insert","end-1c","!"]
  let panes := (← getWindow id).panes
  check "GUI peer edits visible in both panes" ((← tk #[panes[0]!,"get","1.0","end-1c"]) == (← contents id))
  closePane id
  check "GUI close pane keeps text" ((← contents id).endsWith "last!" && (← getWindow id).panes.size == 1)
  install id {text:="abc\ndef\nghi"}
  textCmd id #["mark","set","insert","1.1"]
  selectTo id "3.2" true
  check "GUI rectangular selection" ((← selected id) == "b\ne\nh")
  insertText id "X"
  check "GUI rectangular replacement" ((← contents id) == "aXc\ndXf\ngXi")
  install id {text:="a\nb"}
  textCmd id #["mark","set","insert","1.1"]
  pasteColumn id "XY\nZ\n!"
  check "GUI column paste pads rows" ((← contents id) == "aXY\nbZ\n !")
  install id {text:="abc"}
  dispatch id "toggle_record" #[]
  cmd #["editor",id,"insert_text","X"]
  dispatch id "toggle_record" #[]
  dispatch id "replay" #[]
  for _ in [0:10] do IO.sleep 5; cmd #["update"]
  check "GUI Lean callback and macro replay" ((← contents id) == "XXabc")
  install id {text:="input"}
  dispatch id "select_all" #[]
  startShell id (if onWindows then "powershell -NoProfile -Command \"[Console]::Out.Write([Console]::In.ReadToEnd().ToUpper())\""
    else "tr a-z A-Z") true false
  -- PowerShell can take a few seconds to start on a cold Windows machine.
  for _ in [0:(if onWindows then 2000 else 200)] do
    if (← getWindow id).job.isNone then break
    IO.sleep 10; cmd #["update"]
  check "GUI asynchronous shell filter" ((← contents id) == "INPUT" && (← getWindow id).job.isNone)
  let other ← newWindow {path:="/example/[set injected 1] $name.txt",text:="second"}
  cmd #["wm","geometry",id,"600x400+40+40"]
  cmd #["wm","geometry",other,"600x400+240+160"]
  cmd #["update"]
  activateWindow other
  cmd #["update"]
  let pane := (← getWindow id).pane
  cmd #["event","generate",pane,"<ButtonPress-1>","-x","15","-y","15"]
  cmd #["event","generate",pane,"<ButtonRelease-1>","-x","15","-y","15"]
  cmd #["update"]
  check "GUI content click raises partially covered window"
    ((← tk #["wm","stackorder",id,"isabove",other]) == "1" && (← tk #["focus"]) == pane)
  splitPane id
  let split := (← getWindow id).pane
  activateWindow other
  -- Map the new pane before clicking it: Tk on Windows and X11 drops pointer
  -- events generated for a window that is not mapped yet.
  cmd #["update"]
  cmd #["event","generate",split,"<ButtonPress-1>","-x","15","-y","15"]
  cmd #["event","generate",split,"<ButtonRelease-1>","-x","15","-y","15"]
  cmd #["update"]
  check "GUI split-pane click activates and selects that pane"
    ((← active.get) == id && (← getWindow id).pane == split && (← tk #["focus"]) == split)
  refreshWindowMenu id
  check "GUI Window menu lists all documents" ((← tk #[id++".menu.documents","index","end"]) == "6")
  check "GUI Window menu quotes filenames literally"
    ((← tk #[id++".menu.documents","entrycget","6","-label"]) == "/example/[set injected 1] $name.txt")
  cmd #["wm","iconify",other]
  cmd #[id++".menu.documents","invoke","6"]
  cmd #["update"]
  check "GUI Window menu restores and focuses selected document"
    ((← active.get) == other && (← tk #["wm","state",other]) == "normal" &&
     (← tk #["focus"]) == (← getWindow other).pane)
  change other fun w => {w with doc:={w.doc with path:="renamed.txt"}}
  textCmd other #["insert","end","!"]
  refreshWindowMenu id
  check "GUI Window menu updates renamed and modified labels"
    ((← tk #[id++".menu.documents","entrycget","6","-label"]) == "* renamed.txt")
  closeWindow other
  refreshWindowMenu id
  check "GUI Window menu removes closed documents" ((← tk #[id++".menu.documents","index","end"]) == "5")
  check "GUI activation and menu events raise no background errors" ((← tk #["set","::editorTestErrors"]) == "")
  closeWindow id
  IO.println s!"{← testsPassed.get} GUI tests passed."

-- Opt-in measurements, separate from regression tests. Uses TMPDIR for files.
def sizeBenchmark : IO Unit := do
  tkInit false
  IO.println "Headless file/codec benchmark; GUI responsiveness is not measured."
  for mib in [1,4,8] do
    let text := String.join (List.replicate (mib*1024) (String.ofList (List.replicate 1023 'x') ++ "\n"))
    let (handle,temp) ← IO.FS.createTempFile
    try
      handle.putStr text
      handle.flush
      let start ← IO.monoMsNow
      let doc ← openDocument temp.toString
      let loaded ← IO.monoMsNow
      let saved ← saveDocument doc doc.text temp.toString
      let finished ← IO.monoMsNow
      if saved.original != some text.toUTF8 then throw <| IO.userError "Benchmark byte mismatch"
      IO.println s!"{mib} MiB: open/decode {loaded-start} ms; unchanged save {finished-loaded} ms; exact bytes verified"
    finally
      if ← temp.pathExists then IO.FS.removeFile temp

def main (args : List String) : IO UInt32 := do
  if args.contains "--help" then
    IO.println s!"LeanEdit {appRelease} — native Lean text editor\nUsage: LeanEdit [UTF-8 files…]\n       LeanEdit --self-test\n       LeanEdit --gui-self-test\n       LeanEdit --size-benchmark"
    return 0
  if args.contains "--version" then IO.println s!"LeanEdit {appRelease} (Lean 4.35.0-rc3 → C → {System.Platform.target}; Tcl/Tk 9.0.4)"; return 0
  if args.contains "--size-benchmark" then sizeBenchmark; return 0
  if args.contains "--self-test" then selfTests; return 0
  if args.contains "--gui-self-test" then guiTests; return 0
  try tkInit true
  catch e =>
    IO.eprintln s!"LeanEdit needs a graphical display and could not open one ({e}). On Linux, start it in a desktop session, or set DISPLAY."
    return 1
  let preferenceWarning ← loadPreferences
  initializePolicy
  cmd #["wm","withdraw","."]
  let id ← newWindow
  if let some warning := preferenceWarning then alert id "Preferences" warning
  if onMac then
    script "proc ::tk::mac::Quit {} {editor __app quit_all}"
    script "proc ::tk::mac::OpenDocument {args} {foreach path $args {editor __app open $path}}"
  for path in args do
    if !path.startsWith "-psn_" then
      try discard <| openFile id path catch e => alert id "Cannot open file" (toString e)
  try tkLoop finally removePrintFiles
  return 0
