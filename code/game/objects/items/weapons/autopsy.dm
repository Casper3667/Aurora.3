/obj/item/autopsy_scanner
	name = "autopsy scanner"
	desc = "Records regional wound findings for an autopsy. Internal examination is required for organ findings and toxicology."
	icon = 'icons/obj/item/scanner.dmi'
	icon_state = "autopsy"
	item_state = "autopsy"
	contained_sprite = TRUE
	obj_flags = OBJ_FLAG_CONDUCTABLE
	w_class = WEIGHT_CLASS_SMALL
	origin_tech = list(TECH_MATERIAL = 1, TECH_BIO = 1)
	/// Region tags mapped to independent snapshots of the examination.
	var/list/wdata = list()
	var/list/expected_regions = list()
	var/target_name
	/// Identity is tied to the body; its display name can change independently.
	var/datum/weakref/subject_ref
	var/timeofdeath
	var/examination_time
	var/examiner_conclusion = ""
	var/conclusion_author = ""
	var/conclusion_time
	/// Invalidates a pending conclusion if the examination changes during text entry.
	var/examination_revision = 0

/obj/item/autopsy_scanner/mechanics_hints(mob/user, distance, is_adjacent)
	. = ..()
	. += "Place the subject on a surgical surface and target each body region to scan it."
	. += "Professional Forensics allows scanning unopened regions. Open them to examine internal organs and collect toxicology."
	. += "Use Record Conclusion to add your assessment, then Print Data to produce a report."

/datum/autopsy_data_scanner
	var/organ_name
	var/internal_exam = FALSE
	var/examination_time
	var/internal_examination_time
	/// Wound characteristics mapped to aggregated injury histories, without weapon identities.
	var/list/wounds = list()
	var/list/chemicals = list()
	var/list/internal_findings = list()
	var/list/systemic_findings = list()

/datum/autopsy_data_scanner/Destroy()
	for(var/key in wounds)
		qdel(wounds[key])
	wounds.Cut()
	return ..()

/datum/autopsy_data
	/// Internal damage source, never printed as an identified weapon.
	var/weapon
	var/list/characteristics = list("undetermined trauma")
	var/damage = 0
	var/hits = 0
	var/first_inflicted
	/// Latest injury time; retained under its original name for existing callers.
	var/time_inflicted = 0
	var/antemortem_hits = 0
	var/postmortem_hits = 0
	var/unknown_hits = 0
	var/antemortem_damage = 0
	var/postmortem_damage = 0
	var/unknown_damage = 0

/datum/autopsy_data/proc/copy()
	var/datum/autopsy_data/W = new()
	W.weapon = weapon
	W.characteristics = characteristics.Copy()
	W.damage = damage
	W.hits = hits
	W.first_inflicted = first_inflicted
	W.time_inflicted = time_inflicted
	W.antemortem_hits = antemortem_hits
	W.postmortem_hits = postmortem_hits
	W.unknown_hits = unknown_hits
	W.antemortem_damage = antemortem_damage
	W.postmortem_damage = postmortem_damage
	W.unknown_damage = unknown_damage
	return W

/datum/autopsy_data/proc/merge(datum/autopsy_data/other)
	damage += other.damage
	hits += other.hits
	first_inflicted = min(first_inflicted, other.first_inflicted)
	time_inflicted = max(time_inflicted, other.time_inflicted)
	antemortem_hits += other.antemortem_hits
	postmortem_hits += other.postmortem_hits
	unknown_hits += other.unknown_hits
	antemortem_damage += other.antemortem_damage
	postmortem_damage += other.postmortem_damage
	unknown_damage += other.unknown_damage

/datum/autopsy_data/proc/severity(amount)
	if(amount >= 30)
		return "severe"
	if(amount >= 15)
		return "moderate"
	if(amount >= 5)
		return "light"
	if(amount > 0)
		return "negligible"
	return "not quantified"

/// Reports compatible mechanisms, rather than an exact item or fabricated probability.
/datum/autopsy_data/proc/compatible_sources()
	var/list/sources = list()
	for(var/characteristic in characteristics)
		switch(characteristic)
			if("ballistic trauma")
				sources |= "projectiles or ballistic weapons"
			if("cutting trauma")
				sources |= "edged implements or sharp fragments"
			if("puncture trauma")
				sources |= "pointed implements, teeth, or penetrating fragments"
			if("blunt trauma")
				sources |= "blunt implements, impacts, or falls"
			if("burn injury")
				sources |= "heat, electrical discharge, chemicals, or energy weapons"
			if("neck compression")
				sources |= "manual compression or a ligature"
			if("radiation injury")
				sources |= "ionizing radiation exposure"
	if(!length(sources))
		return "The mechanism could not be determined."
	return english_list(sources)

/obj/item/autopsy_scanner/proc/clear_data()
	for(var/key in wdata)
		qdel(wdata[key])
	wdata.Cut()
	expected_regions.Cut()
	subject_ref = null
	target_name = null
	timeofdeath = null
	examination_time = null
	examiner_conclusion = ""
	conclusion_author = ""
	conclusion_time = null
	examination_revision++

/obj/item/autopsy_scanner/proc/register_subject(mob/living/carbon/human/subject)
	var/new_subject = subject_ref?.resolve() != subject
	if(new_subject)
		clear_data()
		subject_ref = WEAKREF(subject)
	target_name = subject.name
	return new_subject

/obj/item/autopsy_scanner/Destroy()
	clear_data()
	return ..()

/obj/item/autopsy_scanner/proc/add_data(obj/item/organ/external/O)
	var/datum/autopsy_data_scanner/previous = wdata[O.organ_tag]
	var/datum/autopsy_data_scanner/D = new()
	D.organ_name = O.name
	D.internal_exam = !!O.open
	D.examination_time = world.time
	for(var/key in O.autopsy_data)
		var/datum/autopsy_data/W = O.autopsy_data[key]
		var/injury_type = english_list(W.characteristics)
		var/datum/autopsy_data/recorded = D.wounds[injury_type]
		if(recorded)
			recorded.merge(W)
		else
			recorded = W.copy()
			recorded.weapon = null
			D.wounds[injury_type] = recorded

	if(D.internal_exam)
		D.internal_examination_time = world.time
		for(var/chemical in O.trace_chemicals)
			if(O.trace_chemicals[chemical] > 0)
				D.chemicals += chemical
		for(var/obj/item/organ/internal/I in O.internal_organs)
			if(I.get_damage() > 0)
				D.internal_findings += "Injury detected in the [I.name]."
		if(!length(O.internal_organs))
			D.internal_findings += "No internal organs present in this region."
		var/mob/living/carbon/human/subject = O.owner
		if(subject)
			if(subject.getOxyLoss() > 50)
				D.systemic_findings += "Signs of severe oxygen deprivation at internal examination."
			if(subject.getToxLoss() > 50)
				D.systemic_findings += "Signs of systemic toxicity or organ dysfunction at internal examination."
			if(subject.should_have_organ(BP_HEART) && subject.get_blood_volume() < BLOOD_VOLUME_SURVIVE)
				D.systemic_findings += "Critically low blood volume at internal examination."
	else if(previous?.internal_exam)
		// Closing the incision does not erase an earlier internal examination or its dated sample.
		D.internal_exam = TRUE
		D.internal_examination_time = previous.internal_examination_time
		D.chemicals = previous.chemicals.Copy()
		D.internal_findings = previous.internal_findings.Copy()
		D.systemic_findings = previous.systemic_findings.Copy()

	// Re-examining replaces the relevant snapshots rather than adding duplicate wounds.
	qdel(previous)
	wdata[O.organ_tag] = D
	examination_revision++

/obj/item/autopsy_scanner/proc/get_report()
	var/list/external_regions = list()
	var/list/internal_regions = list()
	var/list/unexamined_regions = list()
	var/list/cause_indicators = list()
	for(var/tag in expected_regions)
		if(!wdata[tag])
			unexamined_regions += expected_regions[tag]
	for(var/tag in wdata)
		var/datum/autopsy_data_scanner/D = wdata[tag]
		external_regions += D.organ_name
		if(D.internal_exam)
			internal_regions += D.organ_name

	var/report = "<h2>Autopsy examination report</h2>"
	report += "<b>Subject:</b> [html_encode(target_name)]<br>"
	report += "<b>Last examination:</b> [worldtime2text(examination_time)]<br>"
	if(timeofdeath)
		var/earliest_death = max(0, timeofdeath - 1 MINUTE)
		var/latest_death = min(examination_time, timeofdeath + 1 MINUTE)
		report += "<b>Estimated death interval:</b> [worldtime2text(earliest_death)] to [worldtime2text(latest_death)]<br>"
	else
		report += "<b>Estimated death interval:</b> Not established; subject was not recorded as deceased.<br>"
	report += "<h3>Examination coverage</h3>"
	report += "<b>Externally examined:</b> [html_encode(english_list(external_regions, "none"))]<br>"
	report += "<b>Internally examined:</b> [html_encode(english_list(internal_regions, "none"))]<br>"
	report += "<b>Unexamined regions:</b> [html_encode(english_list(unexamined_regions, "none"))]<br>"
	report += "Missing or detached regions are outside this examination's coverage.<br>"
	report += "<h3>Regional injury findings</h3>"
	report += "Injury events can include damage spreading between regions and do not necessarily represent separate blows. Severity reflects recorded trauma, including treated injuries.<br><br>"
	for(var/tag in wdata)
		var/datum/autopsy_data_scanner/D = wdata[tag]
		report += "<b>[html_encode(D.organ_name)]</b> (examined [worldtime2text(D.examination_time)])<br>"
		if(!length(D.wounds))
			report += "No recorded traumatic injuries.<br>"
		for(var/injury_type in D.wounds)
			var/datum/autopsy_data/W = D.wounds[injury_type]
			report += "<b>[html_encode(injury_type)]</b>: [W.severity(W.damage)]<br>"
			report += "Recorded injury events: [W.hits]<br>"
			report += "Approximate earliest injury: [worldtime2text(round(W.first_inflicted, 1 MINUTE))]<br>"
			report += "Approximate latest injury: [worldtime2text(round(W.time_inflicted, 1 MINUTE))]<br>"
			report += "Before death: [W.antemortem_hits]; after death: [W.postmortem_hits]; undetermined: [W.unknown_hits].<br>"
			if(W.antemortem_hits)
				report += "Before-death injury severity: [W.severity(W.antemortem_damage)]<br>"
			if(W.postmortem_hits)
				report += "After-death injury severity: [W.severity(W.postmortem_damage)]<br>"
			report += "Compatible mechanisms: [W.compatible_sources()]<br>"
			if(W.antemortem_hits && (W.antemortem_damage >= 30 || ("neck compression" in W.characteristics)))
				cause_indicators += "[W.severity(W.antemortem_damage)] [injury_type] affecting the [D.organ_name] before death"
		if(D.internal_exam)
			report += "Internal findings (examined [worldtime2text(D.internal_examination_time)]): [html_encode(english_list(D.internal_findings, "no internal organ injury detected"))]<br>"
			if(length(D.systemic_findings))
				report += "[html_encode(english_list(D.systemic_findings))]<br>"
				cause_indicators |= D.systemic_findings
		else
			report += "Internal organ examination not performed.<br>"
		report += "<br>"

	report += "<h3>Toxicology</h3>"
	if(!length(internal_regions))
		report += "Not performed. Open and scan a region to collect chemical traces.<br>"
	else
		for(var/tag in wdata)
			var/datum/autopsy_data_scanner/D = wdata[tag]
			if(D.internal_exam)
				report += "<b>[html_encode(D.organ_name)]</b> (sampled [worldtime2text(D.internal_examination_time)]): [html_encode(english_list(D.chemicals, "no chemical traces detected"))]<br>"
		report += "Chemical traces establish exposure, not a lethal dose or cause of death. Regions without internal examination were not tested.<br>"
	report += "<h3>Findings relevant to possible cause of death</h3>"
	report += "[html_encode(english_list(cause_indicators, "No major antemortem injury indicators identified in the examined regions."))]<br>"
	report += "These findings do not establish a cause of death. Consider medical history, treatment, toxicology, and unexamined regions.<br>"
	report += "<h3>Examiner conclusion</h3>"
	if(length(examiner_conclusion))
		report += "[replacetext(html_encode(examiner_conclusion), "\n", "<br>")]<br>"
		report += "<b>Recorded by:</b> [html_encode(conclusion_author)]<br>"
		report += "<b>Recorded at:</b> [worldtime2text(conclusion_time)]<br>"
		if(conclusion_time < examination_time)
			report += "This conclusion predates the latest examination; review it against the current findings.<br>"
	else
		report += "No conclusion recorded.<br>"
	return report

/obj/item/autopsy_scanner/verb/record_conclusion()
	set name = "Record Conclusion"
	set category = "Object"
	set src in usr

	if(use_check_and_message(usr))
		return
	if(!length(wdata))
		to_chat(usr, SPAN_WARNING("Scan a subject before recording a conclusion."))
		return
	var/record_revision = examination_revision
	var/conclusion = tgui_input_text(usr, "Record your assessment of the findings and possible cause of death.", "Autopsy Conclusion", examiner_conclusion, multiline = TRUE, encode = FALSE)
	if(isnull(conclusion) || use_check_and_message(usr))
		return
	if(record_revision != examination_revision)
		to_chat(usr, SPAN_WARNING("The examination changed while you were writing. Your conclusion was not saved."))
		return
	examiner_conclusion = copytext(conclusion, 1, MAX_MESSAGE_LEN + 1)
	conclusion_author = usr.name
	conclusion_time = world.time
	to_chat(usr, SPAN_NOTICE("You update the examiner conclusion."))

/obj/item/autopsy_scanner/verb/print_data()
	set name = "Print Data"
	set category = "Object"
	set src in usr

	if(use_check_and_message(usr))
		return
	if(!length(wdata))
		to_chat(usr, SPAN_WARNING("There is no examination data to print."))
		return
	var/mob/user = usr
	var/report = get_report()
	var/report_name = "Autopsy Data ([target_name])"
	visible_message(SPAN_NOTICE("\The [src] rattles and prints out a sheet of paper."))
	playsound(loc, 'sound/items/bureaucracy/print_short.ogg', 50, TRUE)
	var/obj/item/paper/P = new(get_turf(src))
	P.set_content_unsafe(report_name, report)
	P.update_icon()
	user.put_in_hands(P)

/obj/item/autopsy_scanner/attack(mob/living/target_mob, mob/living/user, target_zone)
	var/mob/living/carbon/human/M = target_mob
	if(!istype(M))
		return
	if(!can_operate(M))
		to_chat(user, SPAN_WARNING("Place the subject on a suitable surgical surface first."))
		return
	var/obj/item/organ/external/S = M.get_organ(target_zone)
	if(!S)
		to_chat(user, SPAN_WARNING("You can't scan this body part."))
		return
	var/cancelled = FALSE
	var/require_open_limb = TRUE
	SEND_SIGNAL(user, COMSIG_FORENSICS_USE_AUTOPSY, M, S, &cancelled, &require_open_limb)
	if(cancelled)
		return
	if(!S.open && require_open_limb)
		to_chat(user, SPAN_WARNING("You have to cut the limb open first! Professional Forensics permits external scanning without an incision."))
		return

	if(register_subject(M))
		to_chat(user, SPAN_NOTICE("A new patient has been registered. Purging data for previous patient."))
	timeofdeath = M.timeofdeath
	examination_time = world.time
	expected_regions.Cut()
	for(var/obj/item/organ/external/O in M.organs)
		if(!O.is_stump())
			expected_regions[O.organ_tag] = O.name
	add_data(S)
	user.visible_message(SPAN_NOTICE("\The [user] scans [M.name]'s [S.name] with \the [src]."))
	if(!S.open)
		to_chat(user, SPAN_NOTICE("External findings recorded. Internal examination and toxicology require an opened region."))
	flick("autopsy-scan", src)
	return TRUE
