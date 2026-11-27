# Enforce limits on all Tk text mutation routes, including class/IME bindings.
# Lean supplies these limits and the Local-mode state before creating widgets.
namespace eval ::leanedit {
    variable local 1
    variable localChoice 1
    variable exported 0
    variable textLimit 8388608
    variable undoLimit 8388608
    variable undoBytes
    variable undoOps
}
if {[llength [info commands ::leanedit::clipboardNative]] == 0} {
    rename ::clipboard ::leanedit::clipboardNative
    proc ::clipboard {args} {
        if {$::leanedit::local} {error {Local mode uses the private LeanEdit clipboard.}}
        set ::leanedit::exported 1
        tailcall ::leanedit::clipboardNative {*}$args
    }
}
proc ::leanedit::byteLength {text} {string length [encoding convertto utf-8 $text]}
proc ::leanedit::entryAllowed {text} {expr {[::leanedit::byteLength $text] <= 65536}}
proc ::leanedit::forgetPane {pane} {
    if {[llength [info commands $pane]]} {rename $pane {}}
}
proc ::leanedit::wrapText {pane document} {
    if {[llength [info commands ${pane}.__raw]]} {return}
    rename $pane ${pane}.__raw
    interp alias {} $pane {} ::leanedit::textCommand $pane $document
    bind $pane <Destroy> [list ::leanedit::forgetPane $pane]
    if {![info exists ::leanedit::undoBytes($document)]} {
        set ::leanedit::undoBytes($document) 0
        set ::leanedit::undoOps($document) 0
    }
}
proc ::leanedit::textCommand {pane document command args} {
    set raw ${pane}.__raw
    # Canonicalize mutation abbreviations as Tk does, so "ins" cannot bypass limits.
    set operation [tcl::prefix match {bbox cget compare configure count debug delete dlineinfo dump edit get image index insert mark peer pendingsync replace scan search see sync tag window xview yview} $command]
    if {$operation in {insert replace delete}} {
        set current [::leanedit::byteLength [$raw get 1.0 end-1c]]
        set added 0
        set removed 0
        if {$operation eq "insert"} {
            foreach {text tags} [lrange $args 1 end] {incr added [::leanedit::byteLength $text]}
        } elseif {$operation eq "replace"} {
            set first [$raw index [lindex $args 0]]
            set last [$raw index [lindex $args 1]]
            set finish [$raw index end-1c]
            if {[$raw compare $first > $finish]} {set first $finish}
            if {[$raw compare $last > $finish]} {set last $finish}
            if {[$raw compare $first < $last]} {set removed [::leanedit::byteLength [$raw get $first $last]]}
            foreach {text tags} [lrange $args 2 end] {incr added [::leanedit::byteLength $text]}
        } else {
            # Charge the whole old text for deletes; ranges may overlap.
            set removed $current
        }
        # The native text sentinel newline cannot be deleted. Clamp accounting to
        # the real text and conservatively reject any prospective oversize result.
        set removed [expr {min($current,$removed)}]
        if {$operation ne "delete" && $current-$removed+$added > $::leanedit::textLimit} {
            error {Document would exceed the 8 MiB text limit. Edit was not applied.}
        }
        set cost [expr {$added+$removed}]
        if {$::leanedit::undoBytes($document)+$cost > $::leanedit::undoLimit || $::leanedit::undoOps($document) >= 256} {
            $raw edit reset
            set ::leanedit::undoBytes($document) 0
            set ::leanedit::undoOps($document) 0
        }
        set undo [$raw cget -undo]
        if {$cost > $::leanedit::undoLimit} {$raw configure -undo 0}
        try {
            set result [$raw $operation {*}$args]
        } finally {
            if {$cost > $::leanedit::undoLimit} {$raw configure -undo $undo}
        }
        incr ::leanedit::undoBytes($document) [expr {min($cost,$::leanedit::undoLimit)}]
        incr ::leanedit::undoOps($document)
        return $result
    }
    if {$operation eq "edit" && [lindex $args 0] eq "reset"} {
        set ::leanedit::undoBytes($document) 0
        set ::leanedit::undoOps($document) 0
    }
    tailcall $raw $operation {*}$args
}
