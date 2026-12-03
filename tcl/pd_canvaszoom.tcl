package provide pd_canvaszoom 0.1

namespace eval ::pd_canvaszoom:: {
    # exported procedures
    namespace export zoominit
    namespace export getzdepth

    # exported variables
    variable zsteps
    variable zdepth
    variable font_measure
    variable default_zoom
}

set ::pd_canvaszoom::steps_by_octave 120
set ::pd_canvaszoom::steps_increment 10

namespace eval ::pd_canvaszoom::canvas:: {
    # a namespace for the renamed canvas-procs
}

proc ::pd_canvaszoom::steps2depth {steps} {
    return [expr pow(2, $steps/double($::pd_canvaszoom::steps_by_octave))]
}

proc ::pd_canvaszoom::depth2steps {depth} {
    return [expr int((log($depth) / log(2.0)) * $::pd_canvaszoom::steps_by_octave)]
}

proc ::pd_canvaszoom::set_default_zoom {steps} {
    set ::pd_canvaszoom::default_zoom $steps
    set newpref [::pd_canvaszoom::steps2depth $::pd_canvaszoom::default_zoom]
    set newpref [expr int(100.0 * $newpref)]%
    ::pd_guiprefs::write default_zoom $newpref
}

proc ::pd_canvaszoom::init_default_zoom {} {
    variable default_zoom
    if {[info exists default_zoom]} return;

    set default_zoom [::pd_guiprefs::read default_zoom]
    if { $default_zoom == {}} { set default_zoom 0 }
    if {[string index $default_zoom end] == {%} } {
        set default_zoom [string range $default_zoom 0 end-1]
        set default_zoom [::pd_canvaszoom::depth2steps [expr $default_zoom / 100.0]]
    }
    # round to the nearest steps_increment
    set incrs $::pd_canvaszoom::steps_increment
    set default_zoom [expr round(double($default_zoom) / $incrs) * $incrs]
}

after idle ::pd_canvaszoom::init_default_zoom

proc ::pd_canvaszoom::default_zoom_callback {widget value} {
    set incrs $::pd_canvaszoom::steps_increment
    set value [expr $incrs * int($value / double($incrs))]
    ::pd_canvaszoom::set_default_zoom $value
    set zdepth [expr int([::pd_canvaszoom::steps2depth $value] * 100)]
    ${widget}.l configure -text [_ "Default zoom level: %d%%" ${zdepth}]
}

proc ::pd_canvaszoom::default_zoom_pref_widget {widget} {
    frame $widget
    label ${widget}.l

    if [catch {::ttk::scale ${widget}.z} ] {
        scale ${widget}.z -showvalue false
    }
    set spo $::pd_canvaszoom::steps_by_octave
    ${widget}.z configure \
        -from [expr -1 * $spo] -to [expr 2 * $spo] -orient horizontal \
        -length 300 \
        -command [list ::pd_menucommands::scheduleAction ::pd_canvaszoom::default_zoom_callback ${widget}]

    pack ${widget}.l ${widget}.z -anchor w
    ::pd_canvaszoom::default_zoom_callback ${widget} ${::pd_canvaszoom::default_zoom}
}

# multiplies by "zdepth" all consecutive numbers from the "from"th element.
# process maximum "max_elements" elements.
proc ::pd_canvaszoom::scale_consecutive_numbers {from zdepth max_elements args} {
    set i $from
    set result {}
    set maxi [expr min([llength $args], [expr $from + $max_elements])]
    while {$i < $maxi && [string is double -strict [lindex $args $i]]} {
        lset args $i [expr [lindex $args $i] * $zdepth]
        incr i
    }
    return $args
}

# integer version
proc ::pd_canvaszoom::scale_consecutive_numbers_int {from zdepth max_elements args} {
    set i $from
    set result {}
    set maxi [expr min([llength $args], [expr $from + $max_elements])]
    while {$i < $maxi && [string is double -strict [lindex $args $i]]} {
        lset args $i [expr int([lindex $args $i] * $zdepth)]
        incr i
    }
    return $args
}

# multiply width by zdepth, round to nearest int, minimum 1 if not initially zero;
# 'width' needs to be rounded to avoid strange graphic glitches, visible for example
# with hslider at 94% zoom
proc ::pd_canvaszoom::scale_width {width zdepth} {
    set newwidth [expr round($width * $zdepth)]
    if {$newwidth == 0 && $width != 0} {set newwidth 1}
    return $newwidth
}

# substituted commands for hijacking canvas
proc ::pd_canvaszoom::canvas_command {c method args} {
    set zdepth [getzdepth $c]
    # puts "canvas_command: $c $method $args"

    # itemconfig[ure] always needs to be filtered (even when zdepth==1.0),
    # otherwise outdated _w or _f tags could be left untouched
    if {[string first "itemconfig" $method] == 0} {
        set item [lindex $args 0]
        # scale width
        set widthindex [lsearch -start 1 $args "-width"]
        if {$widthindex != -1} {
            incr widthindex
            set width [lindex $args $widthindex]
            lset args $widthindex [scale_width $width $zdepth]
            # remove width tag
            foreach {tag} [::pd_canvaszoom::canvas::$c gettags $item] {
                if {"_w" in [string range $tag 0 1]} {
                    ::pd_canvaszoom::canvas::$c dtag $item $tag
                }
            }
            # add the new width tag
            ::pd_canvaszoom::canvas::$c addtag _w$width withtag $item
        }
        # scale height
        set heightindex [lsearch -start 1 $args "-height"]
        if {$heightindex != -1} {
            incr heightindex
            set height [lindex $args $heightindex]
            lset args $heightindex [scale_width $height $zdepth]
            # remove height tag
            foreach {tag} [::pd_canvaszoom::canvas::$c gettags $item] {
                if {"_h" in [string range $tag 0 1]} {
                    ::pd_canvaszoom::canvas::$c dtag $item $tag
                }
            }
            # add the new height tag
            ::pd_canvaszoom::canvas::$c addtag _h$height withtag $item
        }
        # scale font
        set fontindex [lsearch -start 1 $args "-font"]
        if {$fontindex != -1} {
            incr fontindex
            set font [lindex $args $fontindex]
            set newfont [scalefont $font [lindex $font 1] $zdepth]
            lset args $fontindex $newfont
            # remove font tag
            foreach {tag} [::pd_canvaszoom::canvas::$c gettags $item] {
                if {"_f" in [string range $tag 0 1]} {
                    ::pd_canvaszoom::canvas::$c dtag $item $tag
                }
            }
            # add the new font tag
            ::pd_canvaszoom::canvas::$c addtag _f[lindex $font 1] withtag $item
        }
    }

    if { $zdepth == 1.0 } { return [::pd_canvaszoom::canvas::$c $method {*}$args] }
    switch $method {
        "create" {
            # get tags index
            set tagsindex [lsearch -start 2 $args "-tags"]
            if {$tagsindex == -1} {
                # "-tag" is also valid!
                set tagsindex [lsearch -start 2 $args "-tag"]
            }
            incr tagsindex

            # scale coordinates
            set args [scale_consecutive_numbers 1 $zdepth 1e6 {*}$args]

            # scale 'width' option, if any
            set widthindex [lsearch -start 2 $args "-width"]
            if {$widthindex != -1} {
                incr widthindex
                set width [lindex $args $widthindex]
                lset args $widthindex [scale_width $width $zdepth]
                # add width tag
                set tags [lindex $args $tagsindex]
                lset args $tagsindex [concat $tags _w$width]
            }

            # scale 'height' option, if any
            set heightindex [lsearch -start 2 $args "-height"]
            if {$heightindex != -1} {
                incr heightindex
                set height [lindex $args $heightindex]
                lset args $heightindex [scale_width $height $zdepth]
                # add height tag
                set tags [lindex $args $tagsindex]
                lset args $tagsindex [concat $tags _h$height]
            }

            # scale font if any
            if {[set fontindex [lsearch -start 2 $args "-font"]] != -1} {
                incr fontindex
                set font [lindex $args $fontindex]
                set realfontsize [lindex $font 1]
                set font [scalefont $font $realfontsize $zdepth]
                lset args $fontindex $font
                # add font tag
                set tags [lindex $args $tagsindex]
                lset args $tagsindex [list {*}$tags _f$realfontsize]
            }
        }
        "move" {
            set args [scale_consecutive_numbers 1 $zdepth 2 {*}$args]
        }
        "moveto" {
            set args [scale_consecutive_numbers 1 $zdepth 2 {*}$args]
        }
        "coords" {
            set args [scale_consecutive_numbers 1 $zdepth 1e6 {*}$args]
        }
        "canvasx" {
            # 'canvasy' and 'canvasy' need to be rounded, since they can be returned to Pd,
            # which assumes that things like mouse coordinates are always integer;
            # if we return floats, accumulating errors can sometimes occur (mostly visible in externals like pdlua)
            return [expr round([::pd_canvaszoom::canvas::$c canvasx [lindex $args 0]] / $zdepth)]
        }
        "canvasy" {
            return [expr round([::pd_canvaszoom::canvas::$c canvasy [lindex $args 0]] / $zdepth)]
        }
        "bbox" {
            set bbox [::pd_canvaszoom::canvas::$c bbox $args]
            # 'bbox' can be requested by externals (e.g cyclone) and returned to Pd, which assumes integer coordinates
            return [scale_consecutive_numbers_int 0 [expr 1.0 / $zdepth] 4 {*}$bbox]
        }
    }

    return [::pd_canvaszoom::canvas::$c $method {*}$args]
}

proc ::pd_canvaszoom::cleanup {canvas} {
    foreach c [list ::${canvas} ::pd_canvaszoom::canvas::${canvas}] {
        catch {
            rename ${c} {}
            unset ::pd_canvaszoom::zsteps($c)
            unset ::pd_canvaszoom::zdepth($c)
        }
    }
}

proc ::pd_canvaszoom::zoominit {mytoplevel} {
    # read or define default_zoom if not already done
    ::pd_canvaszoom::init_default_zoom

    set c [tkcanvas_name $mytoplevel]

    # hijack canvas
    rename $c ::pd_canvaszoom::canvas::$c
    bind $c <Destroy> {+::pd_canvaszoom::cleanup %W}
    proc ::$c {method args} {
        # retreive canvas name from 'info'
        set c [lindex [info level 0] 0]
        return [::pd_canvaszoom::canvas_command $c $method {*}$args]
    }

    # init zoom state to the default zoom level
    set ::pd_canvaszoom::zsteps($c) $::pd_canvaszoom::default_zoom
    set ::pd_canvaszoom::zdepth($c) [pd_canvaszoom::steps2depth $::pd_canvaszoom::zsteps($c)]

    # canvas bindings for mousewheel and mousewheel-button are OS dependent
    # LATER: probably move this to pd_bindings.tcl
    switch -- $::windowingsystem {
        "x11" {
            bind all <${::modifier}-Button-4> \
                {event generate [focus -displayof %W] <${::modifier}-MouseWheel> -delta  120}
            bind all <${::modifier}-Button-5> \
                {event generate [focus -displayof %W] <${::modifier}-MouseWheel> -delta -120}
            bind ${c} <${::modifier}-MouseWheel> {::pd_canvaszoom::delayed_stepzoom %W %D}
            bind ${c} <ButtonPress-2> {%W scan mark %x %y}
            bind ${c} <B2-Motion> {%W scan dragto %x %y 1}
        }
        "aqua" {
            # on MacOS, mousewheel is upside down
            # Tk 8 reports +/-1 per notch; Tk 9 uses +/-120 like other platforms
            if {[package vsatisfies $::tk_version 9]} {
                bind ${c} <${::modifier}-MouseWheel> \
                    {::pd_canvaszoom::delayed_stepzoom %W [expr {-%D}]}
            } else {
                bind ${c} <${::modifier}-MouseWheel> \
                    {::pd_canvaszoom::delayed_stepzoom %W [expr {%D*-120}]}
            }
            # on MacOS mousewheel-button is button-3
            bind ${c} <ButtonPress-3> {%W scan mark %x %y}
            bind ${c} <B3-Motion> {%W scan dragto %x %y 1}
        }
        "win32" {
            bind ${c} <${::modifier}-MouseWheel> {::pd_canvaszoom::delayed_stepzoom %W %D}
            bind ${c} <ButtonPress-2> {%W scan mark %x %y}
            bind ${c} <B2-Motion> {%W scan dragto %x %y 1}
        }
    }

    # Tk>=8.7/9: trackpad motion is <TouchpadScroll> (catch: unknown on Tk8.6).
    # Match aqua MouseWheel inversion; accumulate to discrete ±120 notches.
    set zoomsign [expr {$::windowingsystem eq "aqua" ? -1 : 1}]
    catch {
        bind ${c} <${::modifier}-TouchpadScroll> \
            "::pd_canvaszoom::touchpad_stepzoom %W %D $zoomsign"
    }
}

set ::pd_canvaszoom::touchpad_notch 48
set ::pd_canvaszoom::touchpad_accum 0
proc ::pd_canvaszoom::touchpad_stepzoom {c packed sign} {
    lassign [tk::PreciseScrollDeltas $packed] _ deltaY
    if {$deltaY == 0} {return}
    variable touchpad_accum
    variable touchpad_notch
    set touchpad_accum [expr {$touchpad_accum + $sign * $deltaY}]
    while {abs($touchpad_accum) >= $touchpad_notch} {
        set dir [expr {$touchpad_accum > 0 ? 1 : -1}]
        set touchpad_accum [expr {$touchpad_accum - $dir * $touchpad_notch}]
        ::pd_canvaszoom::delayed_stepzoom $c [expr {$dir * 120}]
    }
}

# scroll so that the point (xcanvas, ycanvas) moves to the window-relative position (xwin, ywin)
proc ::pd_canvaszoom::scroll_point_to {c xcanvas ycanvas xwin ywin} {
    set zdepth $::pd_canvaszoom::zdepth($c)
    set scrollregion [$c cget -scrollregion]
    set x0 [lindex $scrollregion 0]
    set y0 [lindex $scrollregion 1]
    set W [expr [lindex $scrollregion 2] - [lindex $scrollregion 0]]
    set H [expr [lindex $scrollregion 3] - [lindex $scrollregion 1]]
    set scrollx [expr { ($xcanvas * $zdepth - $xwin - $x0) / $W}]
    set scrolly [expr { ($ycanvas * $zdepth - $ywin - $y0) / $H}]
    $c xview moveto $scrollx
    $c yview moveto $scrolly
}

proc ::pd_canvaszoom::delete_toastzoom {w} {
    if [winfo exists $w] {
        destroy $w
    }
}

proc ::pd_canvaszoom::toastzoom {c} {
    variable zdepth
    if { ! [info exists zdepth($c)] } {return}
    set ::pd_canvaszoom::zoomtext($c) "[expr int($zdepth($c) * 100)]%"

    set mytoplevel [winfo toplevel $c]
    set zwindow "${mytoplevel}.canvaszoom"
    if {![winfo exists ${zwindow} ]} {
        frame ${zwindow} -relief solid -borderwidth 1
        label ${zwindow}.label \
            -highlightthick 0 -relief flat -borderwidth 0 \
            -font TkFixedFont \
            -textvariable ::pd_canvaszoom::zoomtext($c)
        pack ${zwindow}.label -expand 1 -fill both
    }
    place ${zwindow} -in $c -x 3 -y 3 -anchor nw
    raise ${zwindow}

    after cancel ::pd_canvaszoom::delete_toastzoom ${zwindow}
    after 1200   ::pd_canvaszoom::delete_toastzoom ${zwindow}
}

set ::pd_canvaszoom::stepzoom_task {}
set ::pd_canvaszoom::accum_steps 0
proc ::pd_canvaszoom::delayed_stepzoom {c steps} {
    variable stepzoom_task
    variable accum_steps
    after cancel $stepzoom_task
    set accum_steps [expr $accum_steps + $steps]
    set stepzoom_task [after idle ::pd_canvaszoom::stepzoom $c $accum_steps]
}

# zoom in (steps>0) or zoom out (steps<0)
proc ::pd_canvaszoom::stepzoom {c steps} {
    set ::pd_canvaszoom::accum_steps 0
    variable zsteps
    # don't zoom if not initialized
    if { ! [info exists zsteps($c)] } { return  }
    set newsteps [expr $zsteps($c) + $steps / [expr 120 / $::pd_canvaszoom::steps_increment]]
    set spo $::pd_canvaszoom::steps_by_octave
    set newsteps [expr min(max($newsteps, [expr -4 * $spo]), [expr 4 * $spo])]
    ::pd_canvaszoom::setzoom $c $newsteps
}

proc ::pd_canvaszoom::setzoom {c steps} {
    variable zdepth
    variable zsteps
    # compute the position of the pointer, relatively to the window and to the canvas
    set xwin [expr {[winfo pointerx $c] - [winfo rootx $c]}]
    set ywin [expr {[winfo pointery $c] - [winfo rooty $c]}]
    set scrollregion [$c cget -scrollregion]
    set x0 [lindex $scrollregion 0]
    set y0 [lindex $scrollregion 1]
    set W [expr [lindex $scrollregion 2] - [lindex $scrollregion 0]]
    set H [expr [lindex $scrollregion 3] - [lindex $scrollregion 1]]
    set left_xview_pix [expr $x0 + [lindex [$c xview] 0] * $W]
    set top_yview_pix [expr $y0 + [lindex [$c yview] 0] * $H]
    set xcanvas [expr ($xwin + $left_xview_pix) / $zdepth($c)]
    set ycanvas [expr ($ywin + $top_yview_pix) / $zdepth($c)]

    set zsteps($c) $steps
    # save old zoom depth
    set oldzdepth $zdepth($c)
    # set new zoom depth
    set zdepth($c) [::pd_canvaszoom::steps2depth $steps]
    # compute scaling factor
    set fact [expr $zdepth($c) / $oldzdepth]
    # scale the canvas
    $c scale all 0 0 $fact $fact
    # update fonts and linewidth
    zoom_text_and_lines $c $oldzdepth $zdepth($c)
    # check new visibility of scrollbars
    ::pdtk_canvas::pdtk_canvas_getscroll $c 1
    # adjust scrolling to keep the (xcanvas, ycanvas) point at the same (xwin, ywin) position on the screen
    scroll_point_to $c $xcanvas $ycanvas $xwin $ywin

    ::pd_canvaszoom::toastzoom $c
}


# return the width of "M" for the given size of the font.
# "fontname" here is [list $family $weight].
# the result is cached because calculation takes time.
proc ::pd_canvaszoom::measure_font {fontname fontsize} {
    # the global array that caches the already computed fonts:
    variable font_measure
    # if 'fontname' hasn't been measured for this fontsize yet, measure and store it
    if {! [info exist font_measure($fontname,$fontsize)]} {
        set family [lindex $fontname 0]
        set weight [lindex $fontname 1]
        set width [font measure [list $family -$fontsize $weight] M]
        set font_measure($fontname,$fontsize) $width
    }
    return $font_measure($fontname,$fontsize)
}

# scale a font so that it's not wider than the original one scaled by zdepth
proc ::pd_canvaszoom::scalefont {font fontsize zdepth} {
    set fontsize [expr int(abs($fontsize))]
    set fontname [list [lindex $font 0] [lindex $font 2]]
    set target_width [expr [measure_font $fontname $fontsize] * $zdepth]
    set new_fontsize [expr int($fontsize * $zdepth)]
    while {$new_fontsize > 0 && [measure_font $fontname $new_fontsize] > $target_width} {
        incr new_fontsize -1
    }
    if {$new_fontsize == 0} {set new_fontsize 1}
    return [lreplace $font 1 1 -$new_fontsize];
}

proc ::pd_canvaszoom::zoom_text_and_lines {c oldzdepth zdepth} {
    foreach {i} [$c find all] {
        if {[string equal [$c type $i] text]} { # adjust fonts of text items
            set fontsize 0
            # get original fontsize from tags if it was already recorded
            foreach {tag} [$c gettags $i] {
                scan $tag {_f%d} fontsize
            }
            # if not, then record current fontsize
            set font [$c itemcget $i -font]
            if {!$fontsize} {
                set fontsize [expr int([lindex $font 1] / $oldzdepth)]
                $c addtag _f$fontsize withtag $i
            }
            # scale font
            set font [scalefont $font $fontsize $zdepth];
            # re-configure
            ::pd_canvaszoom::canvas::$c itemconfigure $i -font $font
        }

        # scale width option
        set width 0
        # get original width from tags if it was previously recorded
        foreach {tag} [$c gettags $i] {
            scan $tag {_w%d} width
        }
        # if not, then record current width and use it
        catch { # protect the case the item doesn't have "-width"
            if {!$width} {
                set width [expr ([$c itemcget $i -width] / $oldzdepth)]
                $c addtag _w$width withtag $i
            }
            # scale
            ::pd_canvaszoom::canvas::$c itemconfigure $i -width [scale_width $width $zdepth]
        }

        # scale height option
        set height 0
        # get original height from tags if it was previously recorded
        foreach {tag} [$c gettags $i] {
            scan $tag {_h%d} height
        }
        # if not, then record current height and use it
        catch { # protect the case the item doesn't have "-height"
            if {!$height} {
                set height [expr ([$c itemcget $i -height] / $oldzdepth)]
                $c addtag _h$height withtag $i
            }
            # scale
            ::pd_canvaszoom::canvas::$c itemconfigure $i -height [scale_width $height $zdepth]
        }
    }
}

proc ::pd_canvaszoom::getzdepth c {
    if [info exists ::pd_canvaszoom::zdepth($c)] {
        return $::pd_canvaszoom::zdepth($c)
    } {
        return 0
    }
}
