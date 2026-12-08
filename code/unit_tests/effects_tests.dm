#ifdef UNIT_TEST
/datum/effect_system/sparks/unit_test_burst
	var/list/particles = list()

/datum/effect_system/sparks/unit_test_burst/emit_particle(turf/spawn_at, direction)
	var/obj/effect/visual/sparks/particle = ..()
	particles += WEAKREF(particle)
	return particle

/datum/unit_test/sparks_reusable_emitter
	name = "EFFECTS: Spark bursts have exact counts and reusable bound emitters"
	groups = list("generic", "create and destroy")

/datum/unit_test/sparks_reusable_emitter/start_test()
	var/turf/spawn_at = locate()
	var/obj/effect/holder = new(spawn_at)
	var/datum/effect_system/sparks/unit_test_burst/emitter = new(spawn_at, FALSE, 3, list(NORTH))
	emitter.bind(holder)
	var/queued_twice = TRUE
	var/halted_twice = TRUE
	var/valid_particles = TRUE
	for(var/iteration in 1 to 2)
		emitter.queue()
		if(!(emitter in SSeffects.effect_systems))
			queued_twice = FALSE
		STOP_EFFECT(emitter)
		if(emitter.process() != EFFECT_HALT)
			halted_twice = FALSE
	for(var/index = 1, index <= length(emitter.particles), index++)
		var/datum/weakref/particle_ref = emitter.particles[index]
		var/obj/effect/visual/sparks/particle = particle_ref.resolve()
		var/expected_direction = (index == 1 || index == 4) ? NONE : NORTH
		if(!particle || particle.loc != spawn_at || particle.move_direction != expected_direction || !particle.started)
			valid_particles = FALSE
		qdel(particle)
	var/count = length(emitter.particles)
	emitter.amount = 0
	emitter.process()
	var/zero_burst_unchanged = length(emitter.particles) == count
	qdel(holder)
	var/deleted_owner_stops = emitter.process() == EFFECT_DESTROY && length(emitter.particles) == count
	qdel(emitter)
	// Exercise the interface used by map emitters with the real burst implementation.
	var/datum/effect_system/sparks/unit_test_burst/map_emitter = new(null, FALSE)
	map_emitter.attach(spawn_at)
	map_emitter.set_up(1, TRUE, spawn_at, NORTH)
	map_emitter.start()
	STOP_EFFECT(map_emitter)
	var/map_burst = map_emitter.process() == EFFECT_HALT && length(map_emitter.particles) == 1
	var/datum/weakref/map_particle_ref = length(map_emitter.particles) ? map_emitter.particles[1] : null
	qdel(map_particle_ref?.resolve())
	qdel(map_emitter)
	TEST_ASSERT(queued_twice && halted_twice, "A bound spark emitter could not emit and halt twice.")
	TEST_ASSERT_EQUAL(count, 6, "Two bursts of three must create exactly six particles.")
	TEST_ASSERT(valid_particles, "Each burst must start on its source turf with one stationary particle and the requested spread.")
	TEST_ASSERT(zero_burst_unchanged, "A zero-sized burst created particles.")
	TEST_ASSERT(deleted_owner_stops, "Deleting a bound owner did not stop its spark emitter.")
	TEST_ASSERT(map_burst, "The map emitter attach/set_up/start interface did not produce its requested burst.")
	return TEST_PASS("Spark counts, directions, zero-sized bursts, and bound emitter ownership behave as specified.")

/obj/effect/visual/sparks/unit_test_clock
	var/move_attempts = 0

/obj/effect/visual/sparks/unit_test_clock/do_step(direction)
	move_attempts++
	return TRUE

/datum/unit_test/sparks_lifecycle
	name = "EFFECTS: Spark lifetime, movement, and fading use explicit deadlines"
	groups = list("generic", "create and destroy")

/datum/unit_test/sparks_lifecycle/start_test()
	// Nullspace isolates ignition; a controlled clock avoids sleeps and map collisions.
	var/obj/effect/visual/sparks/unit_test_clock/particle = new()
	var/started = particle.start(NORTH)
	var/original_timer = particle.pulse_timer
	var/started_twice = particle.start(SOUTH)
	var/one_timer = length(particle._active_timers) == 1 && particle.pulse_timer == original_timer
	var/initial_time = particle.started_at
	var/alive_before_move = particle.update_state(initial_time + 4)
	var/stationary_before_deadline = particle.move_attempts == 0 && particle.alpha == 255
	particle.update_state(initial_time + 5)
	particle.update_state(initial_time + 7)
	var/faded_once = particle.move_attempts == 1 && particle.alpha > 0 && particle.alpha < 255
	var/expired = !particle.update_state(initial_time + 8)
	var/no_late_move = particle.move_attempts == 1
	var/independent = !(particle in SSeffects.visuals) && !(particle in SSeffects.processing_visuals)
	qdel(particle)
	var/timers_cleared = !length(particle._active_timers) && !particle.pulse_timer
	var/obj/effect/visual/sparks/unit_test_clock/delayed = new()
	delayed.start(NORTH)
	var/no_catchup = !delayed.update_state(delayed.started_at + 20) && !delayed.move_attempts
	qdel(delayed)
	TEST_ASSERT(started && !started_twice && one_timer, "Starting a spark twice changed its lifetime or queued duplicate timers.")
	TEST_ASSERT(alive_before_move && stationary_before_deadline, "A spark moved or faded before its deadline.")
	TEST_ASSERT(faded_once && expired && no_late_move, "A spark failed its movement, fade, or expiry deadline.")
	TEST_ASSERT(independent && timers_cleared, "A spark joined the visual processor or retained its timer after deletion.")
	TEST_ASSERT(no_catchup, "A delayed spark callback performed movement after the spark's expiry deadline.")
	return TEST_PASS("Sparks move once, fade, expire at their deadline, and cancel pending work on deletion.")
#endif

#ifdef UNIT_TEST
/datum/effect/effect/system/smoke_spread/unit_test_lifecycle
	var/list/emitted = list()

/datum/effect/effect/system/smoke_spread/unit_test_lifecycle/create_smoke()
	var/obj/effect/smoke/smoke = ..()
	emitted += WEAKREF(smoke)
	return smoke

/datum/unit_test/smoke_spread_cleanup
	name = "EFFECTS: Smoke spread releases deleted particles and cancels pending work"
	groups = list("generic", "create and destroy")
	priority = 900
	async = TRUE
	var/datum/effect/effect/system/smoke_spread/unit_test_lifecycle/emitter
	var/finished = FALSE
	var/probe_deadline

/datum/unit_test/smoke_spread_cleanup/start_test()
	emitter = new()
	emitter.set_up(2, 0, null)
	emitter.start()
	// Cancel a separate spread before its deferred particle creation can run.
	var/datum/effect/effect/system/smoke_spread/unit_test_lifecycle/cancelled = new()
	cancelled.set_up(2, 0, null)
	cancelled.start()
	qdel(cancelled)
	if(length(cancelled._active_timers) || length(cancelled.emitted))
		TEST_FAIL("Deleting a smoke spread did not cancel its deferred creation timers.")
	probe_deadline = world.time + 25 SECONDS
	addtimer(CALLBACK(src, PROC_REF(delete_particles)), 1 SECOND)
	return TRUE

/datum/unit_test/smoke_spread_cleanup/proc/delete_particles()
	if(length(emitter.emitted) != 2 || emitter.total_smoke != 2)
		TEST_FAIL("Smoke spread failed to create and account for exactly two particles.")
	// Each helper returns before waiting for GC; only weak references survive.
	for(var/datum/weakref/smoke_ref as anything in emitter.emitted)
		delete_particle(smoke_ref)
	// A pending movement or expiry timer must release the reservation even when
	// another source deleted its particle. The longest path takes under 14 seconds.
	addtimer(CALLBACK(src, PROC_REF(inspect_cleanup)), 20 SECONDS)

/datum/unit_test/smoke_spread_cleanup/proc/delete_particle(datum/weakref/smoke_ref)
	var/obj/effect/smoke/smoke = smoke_ref.resolve()
	if(!smoke)
		TEST_FAIL("Smoke spread particle expired before the early-deletion fixture ran.")
		return
	TEST_NOTICE("Early-deleted spread particle [text_ref(smoke)]: references before deletion=[refcount(smoke)].")
	qdel(smoke)
	TEST_NOTICE("Early-deleted spread particle [text_ref(smoke)]: references after deletion=[refcount(smoke)], timers=[length(smoke._active_timers)].")

/datum/unit_test/smoke_spread_cleanup/proc/inspect_cleanup()
	if(emitter.total_smoke || length(emitter._active_timers))
		TEST_FAIL("Smoke spread retained particle reservations or pending timers after early deletion: particles=[emitter.total_smoke], timers=[length(emitter._active_timers)].")
	else
		TEST_PASS("Smoke spread cancels deferred creation and releases early-deleted particles without pending work.")
	qdel(emitter)
	emitter = null
	finished = TRUE

/datum/unit_test/smoke_spread_cleanup/check_result()
	if(!finished && world.time > probe_deadline)
		TEST_FAIL("Smoke spread cleanup callbacks timed out; inspect timer and runtime logs.")
		qdel(emitter)
		emitter = null
		finished = TRUE
	return finished

/datum/unit_test/effects_movement_references
	name = "EFFECTS: Movement does not retain deleted temporary effects"
	groups = list("generic", "create and destroy")
	async = TRUE
	var/pending_probes = 0
	var/forced_move_events = 0
	var/probe_deadline

/datum/unit_test/effects_movement_references/start_test()
	probe_deadline = world.time + 10 SECONDS
	for(var/effect_type in list(/obj/effect/visual/sparks, /obj/effect/smoke, /obj/effect/expl_particles))
		for(var/movement in list("stationary", "Move", "step", "diagonal step", "forceMove", "spark callback"))
			if(movement == "spark callback" && effect_type != /obj/effect/visual/sparks)
				continue
			var/list/result = check_references(effect_type, movement)
			TEST_NOTICE("[effect_type] [movement]: moved=[result[1]], references before movement=[result[3]], after movement=[result[4]], after deletion=[result[2]] (expected 2), destination=[result[5]].")
			if(!result[1])
				TEST_FAIL("[effect_type] could not complete the [movement] movement fixture.")
			if(result[7])
				TEST_FAIL("[effect_type] after [movement] remained in the destination turf's opacity_sources after deletion.")
			if(movement == "forceMove" && result[8] != 1)
				TEST_FAIL("[effect_type] forceMove sent [result[8]] movement notifications; expected exactly one.")
			// Immediate counts locate where a reference appears, but transient native
			// movement references must have time to clear before declaring a leak.
			pending_probes++
			addtimer(CALLBACK(src, PROC_REF(probe), result[6], effect_type, movement), 1 SECOND)
	return TRUE

/datum/unit_test/effects_movement_references/proc/check_references(effect_type, movement)
	var/turf/spawn_at = locate()
	var/direction = movement == "diagonal step" ? NORTHEAST : NORTH
	var/turf/destination = get_step(spawn_at, direction)
	var/obj/effect/effect = new effect_type(spawn_at)
	if(istype(effect, /obj/effect/visual/sparks))
		var/obj/effect/visual/sparks/fixture_spark = effect
		fixture_spark.ut_spark_source = "movement fixture: [movement]"
		fixture_spark = null
	effect.ut_gc_probe_token = text_ref(effect)
	// Avoid edge transitions and collision-dependent results on the different test maps.
	effect.anchored = TRUE
	effect.movement_type |= PHASING
	var/before_movement = refcount(effect)
	var/moved = TRUE
	forced_move_events = 0
	if(movement == "forceMove")
		RegisterSignal(effect, COMSIG_MOVABLE_MOVED, PROC_REF(record_forced_movement))
	switch(movement)
		if("Move")
			moved = effect.Move(destination, direction)
		if("step", "diagonal step")
			moved = step(effect, direction)
		if("forceMove")
			moved = effect.forceMove(destination)
		if("spark callback")
			var/obj/effect/visual/sparks/spark = effect
			moved = spark.do_step(direction)
			spark = null
	if(movement != "stationary")
		moved = moved && effect.loc == destination
	if(movement == "forceMove")
		UnregisterSignal(effect, COMSIG_MOVABLE_MOVED)
	var/after_movement = refcount(effect)
	// Do not queue or tick the spark: this isolates movement from fading and lifespan processing.
	qdel(effect)
	// Exactly one reference belongs to this local and one to the GC queue. Return only
	// scalar values so the caller cannot itself keep the deleted effect alive.
	return list(moved, refcount(effect), before_movement, after_movement, "([destination?.x],[destination?.y],[destination?.z])", effect.ut_gc_probe_token, effect in destination?.opacity_sources, forced_move_events)

/datum/unit_test/effects_movement_references/proc/record_forced_movement()
	SIGNAL_HANDLER
	forced_move_events++

/datum/unit_test/effects_movement_references/proc/probe(reference, expected_type, movement)
	if(pending_probes <= 0)
		return
	var/obj/effect/effect = locate(reference)
	pending_probes--
	if(!effect || effect.type != expected_type || effect.ut_gc_probe_token != reference)
		TEST_NOTICE("[expected_type] [movement] [reference]: collected before delayed movement probe.")
		return
	var/references = refcount(effect)
	var/expected_references = 1 + effect_gc_queue_references(effect)
	TEST_NOTICE("[expected_type] [movement] [reference]: references one second after deletion=[references], expected=[expected_references] (probe local plus GC queue entries).")
	// Diagnostic only: this live probe can see temporary references that disappear
	// when its proc returns. The create-and-destroy GC check determines hard deletes.

/datum/unit_test/effects_movement_references/check_result()
	if(pending_probes && world.time > probe_deadline)
		TEST_FAIL("Movement diagnostics timed out with [pending_probes] pending timer callbacks; inspect runtime and timer logs.")
		pending_probes = 0
	if(pending_probes)
		return FALSE
	if(!reported)
		TEST_PASS("Movement fixtures completed, opacity registrations cleared, and delayed reference diagnostics recorded.")
	return TRUE

// Only scalar metadata survives these hooks: keeping an atom, timer, component,
// or callee here would contaminate the reference counts we are investigating.
/datum/unit_test/proc/effect_gc_queue_references(datum/target)
	var/count = 0
	// GC may temporarily retain both old and new packets while advancing queues.
	// Count those legitimate references without making a copy of the queues.
	for(var/queue_index in 1 to length(SSgarbage.queues))
		var/list/queue = SSgarbage.queues[queue_index]
		for(var/packet_index in 1 to length(queue))
			var/list/packet = queue[packet_index]
			if(packet[GC_QUEUE_ITEM_REF] == target)
				count++
	return count

/// Serialize a bounded call chain immediately. Never store /callee values or sources
/// on an effect: they could retain entire proc stacks and create the leak we measure.
/proc/ut_effect_call_path()
	#if defined(OPENDREAM) || defined(SPACEMAN_DMM)
	// These compilers do not expose all of BYOND's /callee and proc metadata.
	// Keep the entire optional diagnostic out of their type checking.
	return "call-path diagnostics require BYOND"
	#else
	var/list/frames = list()
	var/callee/frame = caller
	var/depth = 0
	while(frame && depth < 12)
		var/source_type = istype(frame.src, /datum) ? "[frame.src:type]" : "global"
		var/source_location = "[frame.file]"
		source_location += ":[frame.line]"
		frames += "[frame.proc.type] (src=[source_type], [source_location])"
		frame = frame.caller
		depth++
	return frames.Join(" -> ")
	#endif

/obj/effect
	var/ut_gc_created_at
	var/ut_gc_details
	var/ut_gc_probe_token
	var/ut_gc_creation_path
	var/ut_gc_creation_case

/obj/effect/Initialize(mapload, ...)
	ut_gc_created_at = world.time
	if(istype(src, /obj/effect/smoke) || istype(src, /obj/effect/expl_particles))
		ut_gc_creation_path = ut_effect_call_path()
		ut_gc_creation_case = "[GLOB.ut_create_and_destroy_type]"
	return ..()

/obj/effect/Destroy()
	var/track_gc = istype(src, /obj/effect/smoke) || istype(src, /obj/effect/expl_particles)
	if(track_gc)
		ut_gc_details = "Effect [text_ref(src)] [type]: age=[world.time - ut_gc_created_at], position=([x],[y],[z]), alpha=[alpha], last_move=[last_move], anchored=[anchored], timers_before=[length(_active_timers)], components_before=[length(_datum_components)]"
		ut_gc_details += ", created_during_case=[ut_gc_creation_case], deleted_during_case=[GLOB.ut_create_and_destroy_type]\nCreated via: [ut_gc_creation_path]\nDeleted via: [ut_effect_call_path()]"
	. = ..()
	if(track_gc)
		ut_gc_details += ", timers_after=[length(_active_timers)], components_after=[length(_datum_components)], listening_after=[length(_signal_procs)], listeners_after=[length(_listen_lookup)], contents_after=[length(contents)], vis_contents_after=[length(vis_contents)], nullspace=[isnull(loc)], processing_after=[!!(datum_flags & DF_ISPROCESSING)], references_in_destroy=[refcount(src)] (includes active Destroy stack)"

/obj/effect/dump_harddel_info()
	if(!ut_gc_details)
		return ..()
	if(harddel_deets_dumped)
		return
	harddel_deets_dumped = TRUE
	return ut_gc_details

/datum/unit_test/effects_natural_expiry
	name = "EFFECTS: Temporary effects release references after normal expiry"
	groups = list("generic", "create and destroy")
	priority = 900
	async = TRUE
	var/pending_probes = 0
	var/probe_deadline

/datum/unit_test/effects_natural_expiry/start_test()
	probe_deadline = world.time + 20 SECONDS
	// Nullspace prevents spark ignition and smoke interactions with other fixtures.
	// These helpers return text references, never the objects being measured.
	var/spark_ref = create_spark()
	var/smoke_ref = create_effect(/obj/effect/smoke)
	var/particle_ref = create_effect(/obj/effect/expl_particles)
	pending_probes = 3
	// Use timers because the create-and-destroy test blocks the async test poller
	// while it waits for GC. Sample before the hard-delete queue can erase evidence.
	addtimer(CALLBACK(src, PROC_REF(probe), spark_ref, /obj/effect/visual/sparks), 3 SECONDS)
	addtimer(CALLBACK(src, PROC_REF(probe), particle_ref, /obj/effect/expl_particles), 3 SECONDS)
	addtimer(CALLBACK(src, PROC_REF(probe), smoke_ref, /obj/effect/smoke), 14 SECONDS)
	return TRUE

/datum/unit_test/effects_natural_expiry/proc/create_spark()
	var/obj/effect/visual/sparks/spark = new()
	spark.ut_spark_source = "natural expiry fixture"
	spark.ut_gc_probe_token = text_ref(spark)
	spark.start()
	return spark.ut_gc_probe_token

/datum/unit_test/effects_natural_expiry/proc/create_effect(effect_type)
	var/obj/effect/effect = new effect_type()
	effect.ut_gc_probe_token = text_ref(effect)
	return effect.ut_gc_probe_token

/datum/unit_test/effects_natural_expiry/proc/probe(reference, expected_type)
	if(pending_probes <= 0)
		return
	var/obj/effect/effect = locate(reference)
	pending_probes--
	// An unrelated instance can reuse the same BYOND ref after collection.
	if(!effect || effect.type != expected_type || effect.ut_gc_probe_token != reference)
		TEST_NOTICE("[expected_type] [reference]: no matching instance remains after normal expiry.")
		return
	var/references = refcount(effect)
	var/expected_references = 1 + effect_gc_queue_references(effect)
	TEST_NOTICE("[expected_type] [reference] after normal expiry: deleted=[QDELETED(effect)], references=[references], expected=[expected_references], alpha=[effect.alpha], timers=[length(effect._active_timers)], nullspace=[isnull(effect.loc)].")
	if(!QDELETED(effect))
		TEST_FAIL("[expected_type] [reference] did not expire before its lifecycle probe.")
		qdel(effect)
	// Reference counts here are diagnostic; the GC check runs outside this probe.

/datum/unit_test/effects_natural_expiry/check_result()
	if(pending_probes && world.time > probe_deadline)
		TEST_FAIL("Expiry diagnostics timed out with [pending_probes] pending timer callbacks; inspect runtime and timer logs.")
		pending_probes = 0
	if(pending_probes)
		return FALSE
	if(!reported)
		TEST_PASS("Temporary effects expired normally and lifecycle reference diagnostics were recorded.")
	return TRUE

#if defined(REFERENCE_TRACKING) && defined(REFERENCE_TRACKING_DEBUG)
/obj/effect/unit_test_reference_owner
	// Intentionally retained through Destroy only in this reference-search fixture.
	var/datum/ut_retained_reference

/datum/unit_test/queued_atom_reference_search
	name = "GC: Reference search finds fields on deleted nullspace atoms"
	groups = list("generic", "create and destroy")

/datum/unit_test/queued_atom_reference_search/start_test()
	var/datum/target = new()
	var/obj/effect/unit_test_reference_owner/owner = new()
	owner.ut_retained_reference = target
	qdel(owner)
	var/previous_save_refs = SSgarbage.should_save_refs
	SSgarbage.should_save_refs = TRUE
	target.references_to_clear = 1
	target.search_queued_atom_references(world.time)
	var/found_owner = target.found_refs && target.found_refs["ut_retained_reference"]
	SSgarbage.should_save_refs = previous_save_refs
	// Break the deliberately introduced reference before the normal GC test runs.
	owner.ut_retained_reference = null
	target.found_refs = null
	qdel(target)
	TEST_ASSERT(found_owner, "The reference search missed a retained field on a qdeleted atom in nullspace.")
	return TEST_PASS("The search identifies a deleted nullspace atom's retained reference field.")
#endif
#endif
