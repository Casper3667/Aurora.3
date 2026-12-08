// One processing pass emits one burst. Bound emitters can be queued again.
/datum/effect_system/sparks
	var/amount = 1
	var/list/spread = list()
	#ifdef UNIT_TEST
	var/ut_creation_origin
	var/ut_helper_origin = "direct emitter API"
	var/ut_request_origin
	var/ut_burst_context
	var/ut_particle_index
	#endif

/datum/effect_system/sparks/New(atom/movable/loc, start_immediately = TRUE, amt = 1, list/spread_dirs = list())
	// Configure everything before the emitter can enter the processing queue.
	..(FALSE)
	if(!QDELETED(loc))
		set_loc(loc)
	amount = max(0, round(amt))
	spread = spread_dirs ? spread_dirs.Copy() : list()
	#ifdef UNIT_TEST
	ut_creation_origin = "[ut_spark_request_origin()], time=[world.time], case=[GLOB.ut_create_and_destroy_type]"
	#endif
	if(start_immediately && location)
		queue()

// Map effect emitters use the older effect-system interface.
/datum/effect_system/sparks/proc/attach(atom/target)
	bind(target)

/datum/effect_system/sparks/proc/set_up(n = 1, cardinals_only = FALSE, turf/spawn_at, direction = NONE)
	amount = max(0, round(n))
	set_loc(spawn_at)
	if(direction)
		spread = list(direction)
	else
		spread = cardinals_only ? GLOB.cardinals.Copy() : GLOB.alldirs.Copy()

/datum/effect_system/sparks/proc/start()
	#ifdef UNIT_TEST
	ut_helper_origin = "start(): [ut_spark_request_origin()]"
	#endif
	queue()

#ifdef UNIT_TEST
/datum/effect_system/sparks/queue()
	// queue() coalesces repeated requests; record the request that actually queues.
	if(!(datum_flags & DF_ISPROCESSING))
		ut_request_origin = "[ut_spark_request_origin()], time=[world.time], case=[GLOB.ut_create_and_destroy_type], holder_type=[holder?.type]"
	return ..()
#endif

/datum/effect_system/sparks/process()
	if(holder && QDELETED(holder))
		return EFFECT_DESTROY
	. = ..()
	var/turf/spawn_at = location
	if(!spawn_at || amount <= 0)
		return .
	#ifdef UNIT_TEST
	ut_burst_context = "time=[world.time], position=([spawn_at.x],[spawn_at.y],[spawn_at.z]), amount=[amount], emitter_refs=[refcount(src)], holder_refs=[holder ? refcount(holder) : 0], queued=[src in SSeffects.effect_systems], snapshot=[src in SSeffects.processing_effects], case=[GLOB.ut_create_and_destroy_type]"
	#endif
	// Sound belongs to the burst, rather than stacking once per particle.
	playsound(spawn_at, SFX_SPARKS, 100, TRUE, extrarange = SHORT_RANGE_SOUND_EXTRARANGE)
	for(var/index = 1, index <= amount, index++)
		#ifdef UNIT_TEST
		ut_particle_index = index
		#endif
		// The first particle remains on the source tile, as before.
		var/direction = index > 1 && length(spread) ? pick(spread) : NONE
		emit_particle(spawn_at, direction)

/datum/effect_system/sparks/proc/emit_particle(turf/spawn_at, direction)
	var/obj/effect/visual/sparks/particle = new(spawn_at)
	#ifdef UNIT_TEST
	particle.ut_spark_source = "emitter=[type] [text_ref(src)], particle=[ut_particle_index]; constructed=[ut_creation_origin]; helper=[ut_helper_origin]; requested=[ut_request_origin]; emitted=[ut_burst_context]; particle_refs_before_start=[refcount(particle)]"
	#endif
	particle.start(direction)
	#ifdef UNIT_TEST
	particle.ut_spark_source += ", particle_refs_after_start=[refcount(particle)]"
	#endif
	return particle
