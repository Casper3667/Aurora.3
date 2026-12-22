#define STATUS_OPEN "Open"
#define STATUS_SUBMITTED "Submitted"
#define STATUS_ARCHIVED "Archived"
/datum/computer_file/program/case_dossier
	filename = "case_dossier"
	filedesc = "Case Dossier"
	extended_desc = "Official NTsec program for the handling of investigation cases."
	program_icon_state = "security_record"
	program_key_icon_state = "yellow_key"
	color = LIGHT_COLOR_RED
	size = 6
	requires_ntnet = TRUE
	available_on_ntnet = TRUE
	// Security officers and wardens are allowed to download the program, but not edit it
	required_access_download = /datum/access/horizon/security::id
	required_access_run = /datum/access/horizon/security::id
	usage_flags = PROGRAM_ALL_REGULAR | PROGRAM_STATIONBOUND
	tgui_id = "Casedossier"

	var/list/stored_cases
	var/datum/investigation_case/open_case

/datum/computer_file/program/case_dossier/New(obj/item/modular_computer/comp)
	. = ..()
	stored_cases = GLOB.case_dossier_cases

/datum/computer_file/program/case_dossier/Destroy()
	stored_cases = null
	open_case = null
	return ..()

/// Who is permitted to edit the investigation files. Defaults to forensic staff
/datum/computer_file/program/case_dossier/proc/can_edit(mob/user)
	if(!user)
		return FALSE

	var/obj/item/card/id/I = user.GetIdCard()
	if(!I)
		return FALSE

	return (/datum/access/horizon/forensics_lockers::id in I.access)

/datum/computer_file/program/case_dossier/ui_data(mob/user)
	var/list/data = list()

	data["available_statuses"] = list(STATUS_OPEN, STATUS_SUBMITTED, STATUS_ARCHIVED)
	data["can_edit"] = can_edit(user)
	data["open_case"] = null
	data["cases"] = list()
	data["archived_cases"] = list()
	data["archive_available"] = SSpersistence.case_dossier_archive_available()
	var/singleton/persistent_type/generic/case_dossier_archive/archive_type = GET_SINGLETON(/singleton/persistent_type/generic/case_dossier_archive)
	data["archive_retention_months"] = archive_type.retention_months
	for(var/datum/investigation_case/case_file in GLOB.case_dossier_archive)
		data["archived_cases"] += list(case_file.tgui_data(FALSE))

	if(QDELETED(open_case))
		open_case = null
	if(open_case)
		open_case.send_photo_resources(user)
		data["open_case"] = open_case.tgui_data()

	if(stored_cases)
		for(var/datum/investigation_case/C in stored_cases)
			data["cases"] += list(C.tgui_data(FALSE))

	return data

/datum/investigation_case/proc/tgui_data(var/include_contents = TRUE)
	var/list/data = list()

	data["id"] = "[case_id]"
	data["title"] = title
	data["status"] = status
	data["long_term_archived"] = long_term_archived
	data["archive_pending"] = archive_pending
	data["archived_at"] = archived_at
	data["archived_by"] = archived_by
	data["investigator"] = investigator
	data["created_at"] = created_at
	data["updated_at"] = updated_at
	data["tags"] = tags

	data["victim_count"] = length(victims)
	data["suspect_count"] = length(suspects)
	data["witness_count"] = length(witnesses)
	data["evidence_count"] = length(evidence_refs)
	data["photo_count"] = length(photo_refs)
	data["report_count"] = length(report_refs)

	if(include_contents)
		data["summary"] = summary
		data["timeline"] = timeline
		data["findings"] = findings

		data["victims"] = person_list_tgui_data(victims)
		data["suspects"] = person_list_tgui_data(suspects)
		data["witnesses"] = person_list_tgui_data(witnesses)

		data["evidence"] = evidence_list_tgui_data(evidence_refs)
		data["photos"] = evidence_list_tgui_data(photo_refs)
		data["reports"] = report_list_tgui_data(report_refs)

	return data

/datum/computer_file/program/case_dossier/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(.)
		return

	var/mob/user = ui.user
	if(QDELETED(open_case))
		open_case = null
	var/list/read_actions = list("open_case", "open_archived_case", "print_summary", "print_evidence_log")
	if(!(action in read_actions) && !can_edit(user))
		return FALSE
	var/list/case_actions = list("new_case", "duplicate_case", "delete_case", "set_case_status", "archive_case", "restore_archived_case")
	if(!(action in read_actions) && !(action in case_actions) && open_case && (open_case.long_term_archived || open_case.archive_pending || open_case.status != STATUS_OPEN))
		return FALSE

	switch(action)
		if("new_case")
			create_new_case(user)
			return TRUE

		if("open_case")
			open_case_by_id(params["id"])
			return TRUE

		if("open_archived_case")
			open_case = find_archived_case_by_id(params["id"])
			return TRUE

		if("archive_case")
			return archive_case_by_id(params["id"], user)

		if("restore_archived_case")
			return restore_archived_case_by_id(params["id"], user)

		if("save_case")
			save_open_case(user)
			return TRUE

		if("edit_case_field")
			if(open_case)
				if(params["field"] == "status" && !(params["value"] in list(STATUS_OPEN, STATUS_SUBMITTED, STATUS_ARCHIVED)))
					return FALSE
				open_case.set_field(params["field"], params["value"])
			else
				to_chat(user, SPAN_NOTICE("No open case selected."))
			return TRUE

		if("edit_case_tags")
			if(open_case)
				open_case.set_tags_from_text(params["value"])
			else
				to_chat(user, SPAN_NOTICE("No open case selected."))
			return TRUE

		if("add_person")
			if(open_case)
				open_case.add_person(params["list"])
			else
				to_chat(user, SPAN_NOTICE("No open case selected."))
			return TRUE

		if("edit_person")
			if(open_case)
				open_case.edit_person(params["list"], params["id"], params["field"], params["value"])
			else
				to_chat(user, SPAN_NOTICE("No open case selected."))
			return TRUE

		if("remove_person")
			if(open_case)
				open_case.remove_person(params["list"], params["id"])
			else
				to_chat(user, SPAN_NOTICE("No open case selected."))
			return TRUE

		if("scan_evidence")
			if(open_case)
				open_case.scan_held_evidence(user, user.get_held_type(/obj/item))
			else
				to_chat(user, SPAN_NOTICE("No open case selected."))
			return TRUE

		if("scan_photo")
			if(open_case)
				open_case.scan_held_photo(user, user.get_held_type(/obj/item))
			else
				to_chat(user, SPAN_NOTICE("No open case selected."))
			return TRUE

		if("scan_report")
			if(open_case)
				open_case.scan_held_report(user, user.get_held_type(/obj/item))
			else
				to_chat(user, SPAN_NOTICE("No open case selected."))
			return TRUE

		if("print_summary")
			if(open_case)
				open_case.print_summary(user)
			else
				to_chat(user, SPAN_NOTICE("No open case selected."))
			return TRUE

		if("print_evidence_log")
			if(open_case)
				open_case.print_evidence_log(user)
			else
				to_chat(user, SPAN_NOTICE("No open case selected."))
			return TRUE

		if("set_case_status")
			var/datum/investigation_case/C = find_case_by_id(params["id"])
			if(C && !C.archive_pending && (params["status"] in list(STATUS_OPEN, STATUS_SUBMITTED, STATUS_ARCHIVED)))
				C.set_field("status", params["status"])
			return TRUE

		if("duplicate_case")
			duplicate_case_by_id(params["id"], user)
			return TRUE

		if("delete_case")
			delete_case_by_id(params["id"])
			return TRUE

		if("add_manual_evidence")
			if(open_case)
				open_case.add_manual_evidence(user)
			return TRUE

		if("edit_evidence")
			if(open_case)
				open_case.edit_evidence(params["id"], params["field"], params["value"])
			return TRUE

		if("remove_evidence")
			if(open_case)
				open_case.remove_evidence(params["id"])
			return TRUE

		if("edit_photo")
			if(open_case)
				open_case.edit_photo(params["id"], params["field"], params["value"])
			return TRUE

		if("remove_photo")
			if(open_case)
				open_case.remove_photo(params["id"])
			return TRUE

		if("remove_report")
			if(open_case)
				open_case.remove_report(params["id"])
			return TRUE

/// Starts a new case
/datum/computer_file/program/case_dossier/proc/create_new_case(var/mob/user)
	var/datum/investigation_case/C = new /datum/investigation_case(creator = user)

	stored_cases += C
	open_case = C

/// Finds a new case by its id
/datum/computer_file/program/case_dossier/proc/find_case_by_id(var/id)
	if(!id)
		return null

	for(var/datum/investigation_case/C in stored_cases)
		if("[C.case_id]" == "[id]")
			return C

	return null

/// Opens a case by its id
/datum/computer_file/program/case_dossier/proc/open_case_by_id(var/id)
	var/datum/investigation_case/C = find_case_by_id(id)
	if(!C)
		return FALSE

	open_case = C
	return TRUE

/// Saves the open case
/// Right now it doesn't do much, as the program auto-saves.
/datum/computer_file/program/case_dossier/proc/save_open_case(var/mob/user)
	if(!open_case)
		return FALSE

	open_case.touch()

	if(user)
		to_chat(user, SPAN_NOTICE("You save [open_case.title]."))

	return TRUE

/datum/computer_file/program/case_dossier/proc/delete_case_by_id(var/id)
	var/datum/investigation_case/C = find_case_by_id(id)
	if(!C || C.archive_pending)
		return FALSE

	stored_cases -= C

	if(open_case == C)
		open_case = null

	qdel(C)
	return TRUE

/// Duplicates the case based on the id
/datum/computer_file/program/case_dossier/proc/duplicate_case_by_id(var/id, var/mob/user)
	var/datum/investigation_case/C = find_case_by_id(id)
	if(!C || C.archive_pending)
		return FALSE

	var/datum/investigation_case/N = C.copy_case()

	N.title = "Copy of [C.title]"
	N.created_by = user?.name
	N.created_at = worldtime2text()
	N.updated_at = N.created_at

	stored_cases += N
	open_case = N

	return TRUE

/// Locate an immutable archived record, never a working case.
/datum/computer_file/program/case_dossier/proc/find_archived_case_by_id(id)
	for(var/datum/investigation_case/case_file in GLOB.case_dossier_archive)
		if(case_file.case_id == id)
			return case_file

/datum/computer_file/program/case_dossier/proc/archive_case_by_id(id, mob/user)
	if(!can_edit(user))
		return FALSE
	var/datum/investigation_case/case_file = find_case_by_id(id)
	if(!case_file || case_file.archive_pending || find_archived_case_by_id(id))
		return FALSE
	var/archivist_name = user.name
	case_file.archive_pending = TRUE
	var/saved = FALSE
	try
		saved = SSpersistence.save_case_dossier_archive(case_file, user)
	catch(var/exception/error)
		log_subsystem_persistence_error("Failed to archive case dossier [id].", error)
	if(QDELETED(case_file))
		return saved
	case_file.archive_pending = FALSE
	if(!saved)
		to_chat(user, SPAN_WARNING("The long-term archive is unavailable. Your working case has been kept in Short-Term Storage."))
		return FALSE
	case_file.status = STATUS_ARCHIVED
	case_file.long_term_archived = TRUE
	case_file.archived_at = "[worlddate2text()] [worldtime2text()]"
	case_file.archived_by = archivist_name
	stored_cases -= case_file
	GLOB.case_dossier_archive += case_file
	to_chat(user, SPAN_NOTICE("[case_file.title] has been saved to the Long-Term Archive for six months."))
	return TRUE

/// Restore a new editable case while retaining the original archive record.
/datum/computer_file/program/case_dossier/proc/restore_archived_case_by_id(id, mob/user)
	if(!can_edit(user))
		return FALSE
	var/datum/investigation_case/source = find_archived_case_by_id(id)
	if(!source)
		return FALSE
	var/datum/investigation_case/restored = source.copy_case()
	restored.created_by = user.name
	stored_cases += restored
	open_case = restored
	to_chat(user, SPAN_NOTICE("You restore an editable copy of [source.title] to Short-Term Storage. The archived original is unchanged."))
	return TRUE

#undef STATUS_OPEN
#undef STATUS_SUBMITTED
#undef STATUS_ARCHIVED
