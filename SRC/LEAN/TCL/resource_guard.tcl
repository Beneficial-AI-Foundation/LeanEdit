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
        if {$::leanedit::local} {
            if {![llength $args]} {error {Missing clipboard operation.}}
            set op [tcl::prefix match {append clear get} [lindex $args 0]]
            set rest [lrange $args 1 end]
            while {[llength $rest] && [string match -* [lindex $rest 0]]} {
                set option [lindex $rest 0]
                if {$option eq "--"} {set rest [lrange $rest 1 end]; break}
                if {$option ni {-displayof -type -format} || [llength $rest] < 2} {error {Unsupported clipboard option.}}
                if {$option eq "-type" && [lindex $rest 1] ni {STRING UTF8_STRING}} {error {Private clipboard contains text only.}}
                set rest [lrange $rest 2 end]
            }
            if {$op eq "append"} {
                if {[llength $rest] != 1} {error {Clipboard append needs one text value.}}
                return [leanedit_private_clipboard append [lindex $rest 0]]
            }
            if {[llength $rest]} {error {Unexpected clipboard arguments.}}
            return [leanedit_private_clipboard $op {}]
        }
        set ::leanedit::exported 1
        tailcall ::leanedit::clipboardNative {*}$args
    }
}
# Tk class paste routes use selection get, not always clipboard get.
if {[llength [info commands ::leanedit::selectionNative]] == 0 && [llength [info commands ::selection]]} {
    rename ::selection ::leanedit::selectionNative
    proc ::selection {args} {
        if {$::leanedit::local} {
            if {![llength $args]} {error {Missing selection operation.}}
            set op [tcl::prefix match {clear get handle own} [lindex $args 0]]
            if {$op eq "get"} {return [leanedit_private_clipboard get {}]}
            # No OS selection ownership or export handlers in Local mode.
            return {}
        }
        set ::leanedit::exported 1
        tailcall ::leanedit::selectionNative {*}$args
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
            # Charge the deleted ranges (#36). A missing last end index deletes one
            # character; overlapping ranges are counted twice, then clamped below.
            for {set i 0} {$i < [llength $args]} {incr i 2} {
                set first [$raw index [lindex $args $i]]
                if {$i+1 < [llength $args]} {
                    set last [$raw index [lindex $args [expr {$i+1}]]]
                } else {
                    set last [$raw index "$first +1c"]
                }
                set finish [$raw index end-1c]
                if {[$raw compare $last > $finish]} {set last $finish}
                if {[$raw compare $first < $last]} {incr removed [::leanedit::byteLength [$raw get $first $last]]}
            }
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
