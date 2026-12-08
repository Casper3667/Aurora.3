// -- Spark Procs --
/proc/spark(var/atom/movable/loc, var/amount = 1, var/spread_dirs = GLOB.cardinals)
	#ifdef UNIT_TEST
	var/datum/effect_system/sparks/S = new(get_turf(loc), TRUE, amount, spread_dirs)
	S.ut_request_source = "spark(): case=[GLOB.ut_create_and_destroy_type], [ut_effect_call_path()]"
	#else
	new /datum/effect_system/sparks(get_turf(loc), TRUE, amount, spread_dirs)
	#endif

/proc/bind_spark(var/atom/movable/loc, var/amount = 1, var/spread_dirs = GLOB.cardinals)
	var/datum/effect_system/sparks/S = new(loc, FALSE, amount, spread_dirs)
	S.bind(loc)
	#ifdef UNIT_TEST
	S.ut_request_source = "bind_spark(): holder_type=[loc?.type], case=[GLOB.ut_create_and_destroy_type], [ut_effect_call_path()]"
	#endif
	return S

/proc/single_spark(var/turf/loc)
	spark(loc, spread_dirs = list())
