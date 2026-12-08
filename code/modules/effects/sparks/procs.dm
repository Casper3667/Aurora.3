// Public spark helpers retain their existing calling convention.
/proc/spark(atom/movable/loc, amount = 1, spread_dirs = GLOB.cardinals)
	#ifdef UNIT_TEST
	var/datum/effect_system/sparks/emitter = new(get_turf(loc), TRUE, amount, spread_dirs)
	emitter.ut_helper_origin = "spark(): source_type=[loc?.type]"
	#else
	new /datum/effect_system/sparks(get_turf(loc), TRUE, amount, spread_dirs)
	#endif

/proc/bind_spark(atom/movable/loc, amount = 1, spread_dirs = GLOB.cardinals)
	var/datum/effect_system/sparks/emitter = new(loc, FALSE, amount, spread_dirs)
	emitter.bind(loc)
	#ifdef UNIT_TEST
	emitter.ut_helper_origin = "bind_spark(): source_type=[loc?.type]"
	#endif
	return emitter

/proc/single_spark(turf/loc)
	spark(loc, spread_dirs = list())
