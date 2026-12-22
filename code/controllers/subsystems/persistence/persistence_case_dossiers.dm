/singleton/persistent_type/generic/case_dossier_archive
	/// True only after a successful archive query; prevents writes after failed initialization.
	var/archive_initialized = FALSE
	var/const/retention_months = 6

/singleton/persistent_type/generic/case_dossier_archive/initialization_hook()
	archive_initialized = SSpersistence.load_case_dossier_archive()

/// Loads the archive once per round, rather than issuing SQL on every UI update.
/datum/controller/subsystem/persistence/proc/load_case_dossier_archive()
	if(!map_supports_persistence || !databaseCheckConnection("loading case dossier archive"))
		return FALSE
	var/singleton/persistent_type/generic/case_dossier_archive/archive_type = GET_SINGLETON(/singleton/persistent_type/generic/case_dossier_archive)
	// Apply the shorter retention period to records archived under the old policy too.
	var/datum/db_query/expiry_query = SSdbcore.NewQuery(
		"UPDATE ss13_persistent_generics SET expires_at = LEAST(expires_at, DATE_ADD(created_at, INTERVAL :months MONTH)) WHERE type = :type_id",
		list("type_id" = archive_type.database_id, "months" = archive_type.retention_months)
	)
	expiry_query.Execute()
	var/expiry_updated = databaseCheckQueryResult(expiry_query, "updating case dossier archive retention")
	qdel(expiry_query)
	if(!expiry_updated)
		return FALSE
	var/datum/db_query/query = SSdbcore.NewQuery(
		"SELECT content, created_at FROM ss13_persistent_generics WHERE type = :type_id AND expires_at > NOW()",
		list("type_id" = archive_type.database_id)
	)
	query.Execute()
	if(!databaseCheckQueryResult(query, "loading case dossier archive"))
		qdel(query)
		return FALSE
	while(query.NextRow())
		CHECK_TICK
		var/datum/investigation_case/case_file
		try
			var/list/data = json_decode(query.item[1])
			if(!islist(data) || data["map"] != SSatlas.current_map.path)
				continue
			case_file = new
			if(!case_file.load_archive(data))
				qdel(case_file)
				continue
			if(!length(case_file.archived_at))
				case_file.archived_at = "[query.item[2]]"
			GLOB.case_dossier_archive += case_file
		catch(var/exception/error)
			qdel(case_file)
			log_subsystem_persistence_error("Failed to load an archived case dossier.", error)
	qdel(query)
	return TRUE

/// Whether the program may promise durable archive storage on this map.
/datum/controller/subsystem/persistence/proc/case_dossier_archive_available()
	var/singleton/persistent_type/generic/case_dossier_archive/archive_type = GET_SINGLETON(/singleton/persistent_type/generic/case_dossier_archive)
	return init_success && map_supports_persistence && !prevent_saving && archive_type.archive_initialized

/** Saves immediately. The caller must retain the working case if SQL or serialization fails. */
/datum/controller/subsystem/persistence/proc/save_case_dossier_archive(datum/investigation_case/case_file, mob/user)
	if(!case_dossier_archive_available() || !databaseCheckConnection("archiving case dossier"))
		return FALSE
	var/singleton/persistent_type/generic/case_dossier_archive/archive_type = GET_SINGLETON(/singleton/persistent_type/generic/case_dossier_archive)
	var/list/data = case_file.serialize_archive()
	data["archived_by"] = user.name
	data["archived_at"] = "[worlddate2text()] [worldtime2text()]"
	var/datum/db_query/query = SSdbcore.NewQuery(
		"INSERT INTO ss13_persistent_generics (type, attribute, created_at, expires_at, content) VALUES (:type_id, :attribute, NOW(), DATE_ADD(NOW(), INTERVAL :months MONTH), :content)",
		list(
			"type_id" = archive_type.database_id,
			"attribute" = md5("[SSatlas.current_map.path]:[case_file.case_id]"),
			"months" = archive_type.retention_months,
			"content" = json_encode(data)
		)
	)
	query.Execute()
	var/success = databaseCheckQueryResult(query, "archiving case dossier")
	qdel(query)
	return success
