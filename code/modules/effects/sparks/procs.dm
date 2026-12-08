// Public spark helpers retain their existing calling convention.
/proc/spark(atom/movable/loc, amount = 1, spread_dirs = GLOB.cardinals)
	#ifdef UNIT_TEST
	var/datum/effect_system/sparks/emitter = new(get_turf(loc), TRUE, amount, spread_dirs)
	emitter.ut_helper_origin = "spark(): [ut_spark_request_origin()], source_type=[loc?.type]"
	#else
	new /datum/effect_system/sparks(get_turf(loc), TRUE, amount, spread_dirs)
	#endif

/proc/bind_spark(atom/movable/loc, amount = 1, spread_dirs = GLOB.cardinals)
	var/datum/effect_system/sparks/emitter = new(loc, FALSE, amount, spread_dirs)
	emitter.bind(loc)
	#ifdef UNIT_TEST
	emitter.ut_helper_origin = "bind_spark(): [ut_spark_request_origin()], source_type=[loc?.type]"
	#endif
	return emitter

/proc/single_spark(turf/loc)
	spark(loc, spread_dirs = list())

#ifdef UNIT_TEST
/// Read just the requesting frame's proc/file/line and immediately return text.
/// No caller objects, argument lists, or stack chains survive this helper.
/proc/ut_spark_request_origin()
	#if defined(OPENDREAM) || defined(SPACEMAN_DMM)
	return "request-site metadata requires BYOND"
	#else
	if(!caller?.caller)
		return "no requesting frame"
	return "[caller.caller.proc.type] at [caller.caller.file]:[caller.caller.line]"
	#endif
#endif
