# Headless policy tests with a fake widget boundary. Real-widget cases are also
# in --gui-self-test. The fake records whether rejected edits reach the boundary.
namespace eval ::guardtest {
    variable text 12345678
    variable touched 0
    variable resets 0
    variable passed {}
}
proc ::guardtest::index {value} {
    if {$value eq "1.0"} {return 0}
    if {$value eq "end-1c"} {return [string length $::guardtest::text]}
    if {$value eq "end"} {return [expr {[string length $::guardtest::text]+1}]}
    return $value
}
proc ::guardtest::pane.__raw {operation args} {
    switch -- $operation {
        get {
            set a [::guardtest::index [lindex $args 0]]
            set b [::guardtest::index [lindex $args 1]]
            return [string range "$::guardtest::text\n" $a [expr {$b-1}]]
        }
        index {return [::guardtest::index [lindex $args 0]]}
        compare {lassign $args a op b; return [expr "$a $op $b"]}
        cget {return 1}
        configure {return}
        edit {if {[lindex $args 0] eq "reset"} {incr ::guardtest::resets}; return}
        insert {
            incr ::guardtest::touched
            foreach {text tags} [lrange $args 1 end] {append ::guardtest::text $text}
        }
        replace {
            incr ::guardtest::touched
            set a [::guardtest::index [lindex $args 0]]
            set b [expr {[::guardtest::index [lindex $args 1]]-1}]
            set replacement {}
            foreach {text tags} [lrange $args 2 end] {append replacement $text}
            set ::guardtest::text [string replace $::guardtest::text $a $b $replacement]
        }
        delete {
            incr ::guardtest::touched
            set a [::guardtest::index [lindex $args 0]]
            set b [expr {[::guardtest::index [lindex $args 1]]-1}]
            set ::guardtest::text [string replace $::guardtest::text $a $b]
        }
        default {error "Unexpected fake widget operation: $operation"}
    }
}
proc ::guardtest::assert {name condition} {
    if {!$condition} {error "Resource guard regression: $name"}
    lappend ::guardtest::passed $name
}
set savedLimit $::leanedit::textLimit
set savedUndoLimit $::leanedit::undoLimit
set ::leanedit::textLimit 8
set ::leanedit::undoBytes(test) 0
set ::leanedit::undoOps(test) 0
set rc [catch {::leanedit::textCommand ::guardtest::pane test insert end x}]
::guardtest::assert {Tcl guard rejects overflow before mutation} [expr {$rc==1 && $::guardtest::touched==0}]
set rc [catch {::leanedit::textCommand ::guardtest::pane test replace end-1c end x}]
::guardtest::assert {Tcl guard does not count sentinel as removable text} [expr {$rc==1 && $::guardtest::touched==0}]
set rc [catch {::leanedit::textCommand ::guardtest::pane test ins end x}]
::guardtest::assert {Tcl guard checks abbreviated mutations} [expr {$rc==1 && $::guardtest::touched==0}]
set rc [catch {::leanedit::textCommand ::guardtest::pane test insert end a {} b {}}]
::guardtest::assert {Tcl guard sums all insertion segments} [expr {$rc==1 && $::guardtest::touched==0}]
::leanedit::textCommand ::guardtest::pane test replace 1.0 end ok
::guardtest::assert {Tcl guard allows shrinking replacements} [expr {$::guardtest::text eq "ok"}]
::leanedit::textCommand ::guardtest::pane test insert end 123456
::guardtest::assert {Tcl guard accepts exact text budget} [expr {$::guardtest::text eq "ok123456"}]
set ::leanedit::undoLimit 1
::leanedit::textCommand ::guardtest::pane test replace 1.0 end x
::guardtest::assert {Tcl guard resets undo when byte budget is exceeded} [expr {$::guardtest::resets>0}]
set oldResets $::guardtest::resets
set ::leanedit::undoOps(test) 256
::leanedit::textCommand ::guardtest::pane test insert end y
::guardtest::assert {Tcl guard bounds accumulated undo operations} [expr {$::guardtest::resets>$oldResets}]
set ::guardtest::text abcdefgh
set ::leanedit::undoLimit 4
set ::leanedit::undoBytes(test) 0
set ::leanedit::undoOps(test) 0
set oldResets $::guardtest::resets
::leanedit::textCommand ::guardtest::pane test delete 2 3
::leanedit::textCommand ::guardtest::pane test delete 2 3
::guardtest::assert {Tcl guard charges a delete by the deleted text, not the whole document} [expr {$::guardtest::resets==$oldResets && $::guardtest::text eq "abefgh" && $::leanedit::undoBytes(test)==2}]
set ::leanedit::textLimit $savedLimit
set ::leanedit::undoLimit $savedUndoLimit
unset ::leanedit::undoBytes(test) ::leanedit::undoOps(test)
set ::guardtest::passed
