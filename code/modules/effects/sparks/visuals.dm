// Keep the public path, but use an independent lifetime instead of /visual ticking.
/obj/effect/visual/sparks
	parent_type = /obj/effect
	name = "sparks"
	icon_state = "sparks"
	anchored = TRUE
	simulated = FALSE
	mouse_opacity = MOUSE_OPACITY_TRANSPARENT
	/// Times are deciseconds, measured from start(), independent of subsystem ticks.
	var/duration = 8
	var/move_delay = 5
	var/fade_duration = 2
	var/started_at
	var/started = FALSE
	var/move_direction = NONE
	var/movement_attempted = FALSE
	var/pulse_timer

/obj/effect/visual/sparks/proc/start(direction = NONE)
	if(QDELETED(src) || started)
		return FALSE
	started = TRUE
	started_at = world.time
	move_direction = direction
	pulse_timer = addtimer(CALLBACK(src, PROC_REF(pulse)), 1, TIMER_STOPPABLE | TIMER_DELETE_ME)
	return TRUE

/obj/effect/visual/sparks/proc/pulse()
	pulse_timer = null
	if(QDELETED(src))
		return
	if(!update_state(world.time))
		qdel(src)
		return
	pulse_timer = addtimer(CALLBACK(src, PROC_REF(pulse)), 1, TIMER_STOPPABLE | TIMER_DELETE_ME)

/// The clock is explicit so movement and fading can be tested without sleeping.
/// A delayed callback never replays missed ignition pulses or extends the lifetime.
/obj/effect/visual/sparks/proc/update_state(now)
	if(QDELETED(src) || !started)
		return FALSE
	var/age = now - started_at
	if(age >= duration)
		return FALSE
	if(move_direction && !movement_attempted && age >= move_delay)
		movement_attempted = TRUE
		do_step(move_direction)
		if(QDELETED(src))
			return FALSE
	var/turf/current_turf = get_turf(src)
	if(current_turf)
		current_turf.hotspot_expose(1000, 100)
		if(QDELETED(src))
			return FALSE
	alpha = age <= duration - fade_duration ? 255 : round(255 * (duration - age) / fade_duration)
	return TRUE

/obj/effect/visual/sparks/proc/do_step(direction)
	if(QDELETED(src))
		return FALSE
	return step(src, direction)

/obj/effect/visual/sparks/Destroy()
	#ifdef UNIT_TEST
	// Store only text and numbers; never capture a caller, timer, owner, or turf.
	ut_spark_details = "Spark [text_ref(src)]: source=[ut_spark_source], age=[started ? world.time - started_at : -1], position=([x],[y],[z]), started=[started], moved=[movement_attempted], direction=[move_direction], alpha=[alpha], timers_before=[length(_active_timers)]"
	#endif
	if(pulse_timer)
		deltimer(pulse_timer)
		pulse_timer = null
	move_direction = NONE
	. = ..()
	#ifdef UNIT_TEST
	ut_spark_details += ", timers_after=[length(_active_timers)], pulse_timer_after=[pulse_timer], nullspace=[isnull(loc)], queued=[src in SSeffects.visuals], snapshot=[src in SSeffects.processing_visuals], deleted_during_case=[GLOB.ut_create_and_destroy_type]."
	#endif

#ifdef UNIT_TEST
/obj/effect/visual/sparks
	var/ut_spark_source = "direct construction"
	var/ut_spark_details

/obj/effect/visual/sparks/dump_harddel_info()
	if(harddel_deets_dumped)
		return
	harddel_deets_dumped = TRUE
	return ut_spark_details
#endif
