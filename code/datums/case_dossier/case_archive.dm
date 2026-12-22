GLOBAL_LIST_EMPTY(case_dossier_archive)

/** Fixed serialization fields shared by the archive writer and reader. */
GLOBAL_LIST_INIT(case_archive_text_fields, list("case_id", "title", "investigator", "summary", "timeline", "findings", "created_by", "created_at", "updated_at", "archived_at", "archived_by"))
GLOBAL_LIST_INIT(case_archive_evidence_fields, list("id", "label", "evidence_type", "location", "evidence_locker", "collected_by", "collected_at", "notes"))
GLOBAL_LIST_INIT(case_archive_report_fields, list("id", "title", "evidence_type", "author", "created_at", "collected_by", "collected_at", "scanned_by", "scanned_at", "content", "notes"))

/// Copies only the explicitly allowed text fields of a dossier record.
/proc/case_archive_text_data(datum/record, list/fields)
	var/list/data = list()
	for(var/field in fields)
		data[field] = record.vars[field]
	return data

/// Restores only known string fields; saved data cannot name arbitrary datum variables.
/proc/case_archive_restore_text(datum/record, list/data, list/fields)
	for(var/field in fields)
		if(istext(data[field]))
			record.vars[field] = data[field]

/// Copies a list of string IDs/tags, excluding malformed saved entries.
/proc/case_archive_string_list(value)
	var/list/result = list()
	if(islist(value))
		for(var/entry in value)
			if(istext(entry))
				result += entry
	return result

/datum/investigation_case/proc/serialize_archive()
	var/list/data = case_archive_text_data(src, GLOB.case_archive_text_fields)
	data["version"] = 1
	data["map"] = SSatlas.current_map.path
	data["tags"] = tags.Copy()
	data["person_uid"] = person_uid
	data["evidence_uid"] = evidence_uid
	data["photo_uid"] = photo_uid
	data["report_uid"] = report_uid
	for(var/list_name in list("victims", "suspects", "witnesses"))
		var/list/people = list()
		for(var/datum/investigation_person/person in get_person_list(list_name))
			people += list(person.tgui_data())
		data[list_name] = people

	var/list/saved_evidence = list()
	for(var/datum/evidence_item/evidence in evidence_refs)
		var/list/entry = case_archive_text_data(evidence, GLOB.case_archive_evidence_fields)
		entry["linked_people"] = evidence.linked_people.Copy()
		saved_evidence += list(entry)
	data["evidence"] = saved_evidence

	var/list/saved_photos = list()
	for(var/datum/evidence_item/photo/photo in photo_refs)
		var/list/entry = case_archive_text_data(photo, GLOB.case_archive_evidence_fields)
		entry["scribble"] = photo.scribble
		entry["linked_people"] = photo.linked_people.Copy()
		entry["linked_evidence"] = photo.linked_evidence.Copy()
		if(photo.img)
			var/savefile/image_save = get_dummy_savefile()
			WRITE_FILE(image_save["image"], photo.img)
			entry["image"] = image_save.ExportText("/")
		saved_photos += list(entry)
	data["photos"] = saved_photos

	var/list/saved_reports = list()
	for(var/datum/case_dossier_report/report in report_refs)
		saved_reports += list(case_archive_text_data(report, GLOB.case_archive_report_fields))
	data["reports"] = saved_reports
	return data

/// Reconstructs a full dossier, including report HTML, links and photo image data.
/datum/investigation_case/proc/load_archive(list/data)
	if(data["version"] != 1 || !istext(data["case_id"]) || !length(data["case_id"]))
		return FALSE
	case_archive_restore_text(src, data, GLOB.case_archive_text_fields)
	status = "Archived"
	long_term_archived = TRUE
	tags = case_archive_string_list(data["tags"])
	for(var/field in list("person_uid", "evidence_uid", "photo_uid", "report_uid"))
		if(isnum(data[field]))
			vars[field] = max(1, round(data[field]))
	// IDs must remain unique even when several rounds run on the same IC date.
	var/list/id_parts = splittext(case_id, "-")
	GLOB.case_dossier_uid = max(GLOB.case_dossier_uid, text2num(id_parts[length(id_parts)]) + 1)

	for(var/list_name in list("victims", "suspects", "witnesses"))
		var/list/people = get_person_list(list_name)
		var/list/saved_people = data[list_name]
		if(!islist(saved_people))
			continue
		for(var/list/entry in saved_people)
			var/datum/investigation_person/person = new
			case_archive_restore_text(person, entry, list("id", "name", "role", "notes"))
			people += person

	var/list/saved_evidence = data["evidence"]
	if(islist(saved_evidence))
		for(var/list/entry in saved_evidence)
			var/datum/evidence_item/evidence = new
			case_archive_restore_text(evidence, entry, GLOB.case_archive_evidence_fields)
			evidence.linked_people = case_archive_string_list(entry["linked_people"])
			evidence_refs += evidence

	var/list/saved_photos = data["photos"]
	if(islist(saved_photos))
		for(var/list/entry in saved_photos)
			var/datum/evidence_item/photo/photo = new
			case_archive_restore_text(photo, entry, GLOB.case_archive_evidence_fields)
			case_archive_restore_text(photo, entry, list("scribble"))
			photo.linked_people = case_archive_string_list(entry["linked_people"])
			photo.linked_evidence = case_archive_string_list(entry["linked_evidence"])
			photo_refs += photo
			// Photos from different rounds may originally have had the same resource ID.
			photo.photo_id = "archive_[md5(case_id)]_[photo.id]"
			if(istext(entry["image"]) && length(entry["image"]))
				var/savefile/image_save = get_dummy_savefile()
				image_save.ImportText("/", entry["image"])
				var/icon/saved_image
				image_save["image"] >> saved_image
				if(isicon(saved_image))
					photo.img = saved_image

	var/list/saved_reports = data["reports"]
	if(islist(saved_reports))
		for(var/list/entry in saved_reports)
			var/datum/case_dossier_report/report = new
			case_archive_restore_text(report, entry, GLOB.case_archive_report_fields)
			report_refs += report
	return TRUE
