#define DETECTIVE_BOARD_MAX_CASES 8
#define DETECTIVE_BOARD_MAX_EVIDENCE_PER_CASE 40
#define DETECTIVE_BOARD_MAX_EVIDENCE_X 1300
#define DETECTIVE_BOARD_MAX_EVIDENCE_Y 1000

#define DETECTIVE_BOARD_EVIDENCE_PHOTO "photo"
#define DETECTIVE_BOARD_EVIDENCE_PAPER "paper"
#define DETECTIVE_BOARD_EVIDENCE_ITEM "item"
#define DETECTIVE_BOARD_EVIDENCE_NOTE "note"

/**
 * A notice board used to arrange papers and photographs into investigation cases.
 * Evidence can be moved around and connected with string through the TGUI.
 */
/obj/structure/noticeboard/caseboard
	name = "caseboard"
	desc = "A corkboard for arranging evidence and linking it together with red string."
	notice_limit = 20
	use_tgui = TRUE
	/// Prevents two asynchronous attachment prompts from taking the same item.
	var/attaching_evidence = FALSE
	/// The cases stored on this board.
	var/list/datum/detective_board_case/cases = list()
	/// One-based index of the case currently displayed.
	var/current_case = 0
	/// Colors offered for case tabs.
	var/static/list/case_colors = list("red", "orange", "yellow", "green", "blue", "violet")
	/// Curated colors offered for strings between evidence.
	var/static/list/string_colors = list("red", "orange", "yellow", "green", "blue", "violet", "white")

/obj/structure/noticeboard/caseboard/Initialize(mapload)
	// Do not call the parent implementation: ordinary noticeboards absorb loose papers
	// from their turf, but evidence needs a case and player-supplied metadata first.
	return ..(FALSE)

/obj/structure/noticeboard/caseboard/mechanics_hints(mob/user, distance, is_adjacent)
	. += ..()
	. += "Click [src] to open its caseboard."
	. += "Use a <b>paper or photograph</b> on [src] to add it to the open case."
	. += "The interface can create notes or snapshot an item in your active hand without taking it."
	. += "Drag evidence by its card. Click a pin and then another evidence card to connect them."

/obj/structure/noticeboard/caseboard/attack_hand(mob/user)
	ui_interact(user)

// The parent noticeboard exposes legacy browser links which do not know about
// cases or connections. All caseboard interactions must go through TGUI.
/obj/structure/noticeboard/caseboard/Topic(href, href_list)
	return

/obj/structure/noticeboard/caseboard/attackby(obj/item/attacking_item, mob/user)
	if(!istype(attacking_item, /obj/item/paper) && !istype(attacking_item, /obj/item/photo))
		return ..()

	if(!length(cases) || current_case < 1 || current_case > length(cases))
		to_chat(user, SPAN_WARNING("Create or select a case before adding evidence."))
		return TRUE
	if(notices >= notice_limit)
		to_chat(user, SPAN_WARNING("[src] cannot hold any more evidence."))
		return TRUE
	var/datum/detective_board_case/selected_case = cases[current_case]
	if(length(selected_case.evidence) >= DETECTIVE_BOARD_MAX_EVIDENCE_PER_CASE)
		to_chat(user, SPAN_WARNING("This case cannot hold any more evidence cards."))
		return TRUE
	if(attaching_evidence)
		to_chat(user, SPAN_WARNING("Someone is already pinning evidence to [src]."))
		return TRUE

	attaching_evidence = TRUE
	var/evidence_name = sanitizeSafe(tgui_input_text(user, "Give this evidence a label.", "Detective Caseboard", default = attacking_item.name, max_length = MAX_NAME_LEN, encode = FALSE), MAX_NAME_LEN, FALSE)
	if(!evidence_name)
		evidence_name = attacking_item.name
	var/evidence_description = sanitizeSafe(tgui_input_text(user, "Describe the evidence.", "Detective Caseboard", default = "", multiline = TRUE, max_length = 512, encode = FALSE), 512, FALSE)
	if(isnull(evidence_description))
		evidence_description = ""

	if(QDELETED(attacking_item) || QDELETED(user) || !Adjacent(user) || attacking_item.loc != user)
		attaching_evidence = FALSE
		return TRUE

	user.drop_from_inventory(attacking_item, src)
	if(attacking_item.loc != src)
		attaching_evidence = FALSE
		return TRUE

	attacking_item.add_fingerprint(user)
	add_fingerprint(user)
	add_evidence_to_case(selected_case, new /datum/detective_board_evidence(evidence_name, evidence_description, attacking_item))
	notices++
	attaching_evidence = FALSE
	update_icon()
	to_chat(user, SPAN_NOTICE("You pin [attacking_item] to [src]."))
	SStgui.update_uis(src)
	return TRUE

/obj/structure/noticeboard/caseboard/ui_state(mob/user)
	return GLOB.physical_state

/obj/structure/noticeboard/caseboard/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "DetectiveBoard", capitalize_first_letters(name), 1200, 800)
		ui.open()

/obj/structure/noticeboard/caseboard/ui_data(mob/user)
	var/list/data = list()
	var/list/data_cases = list()

	for(var/datum/detective_board_case/board_case in cases)
		var/list/case_data = list(
			"ref" = REF(board_case),
			"name" = board_case.name,
			"color" = board_case.color,
		)
		var/list/evidence_data = list()
		var/list/case_connections = list()

		for(var/datum/detective_board_evidence/evidence in board_case.evidence)
			var/list/connection_refs = list()
			for(var/datum/detective_board_evidence/connected_evidence in evidence.connections)
				connection_refs += REF(connected_evidence)

			var/list/entry = list(
				"ref" = REF(evidence),
				"name" = evidence.name,
				"description" = evidence.description,
				"type" = evidence.evidence_type,
				"x" = evidence.x,
				"y" = evidence.y,
				"connections" = connection_refs,
			)

			if(evidence.evidence_type == DETECTIVE_BOARD_EVIDENCE_PHOTO)
				var/obj/item/photo/photo = evidence.item
				var/resource_name = "caseboard_photo_[photo.id].png"
				send_rsc(user, photo.img, resource_name)
				entry["photo_url"] = resource_name
			else if(evidence.evidence_type == DETECTIVE_BOARD_EVIDENCE_PAPER)
				var/obj/item/paper/paper = evidence.item
				entry["text"] = paper.info
			else if(evidence.evidence_type == DETECTIVE_BOARD_EVIDENCE_ITEM)
				entry["icon_url"] = evidence.icon_data

			evidence_data += list(entry)

			for(var/datum/detective_board_evidence/connected_evidence in evidence.connections)
				if(board_case.evidence.Find(evidence) > board_case.evidence.Find(connected_evidence))
					continue
				var/connection_color = evidence.connection_colors[REF(connected_evidence)]
				if(!(connection_color in string_colors))
					connection_color = "red"
				case_connections += list(list(
					"color" = connection_color,
					"from" = pin_position(evidence),
					"to" = pin_position(connected_evidence),
					"from_ref" = REF(evidence),
					"to_ref" = REF(connected_evidence),
				))

		case_data["evidences"] = evidence_data
		case_data["connections"] = case_connections
		data_cases += list(case_data)

	data["cases"] = data_cases
	data["current_case"] = current_case
	data["string_colors"] = string_colors
	return data

/obj/structure/noticeboard/caseboard/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(.)
		return

	var/mob/user = ui.user
	add_fingerprint(user)

	switch(action)
		if("add_case")
			if(length(cases) >= DETECTIVE_BOARD_MAX_CASES)
				to_chat(user, SPAN_WARNING("[src] cannot hold more than [DETECTIVE_BOARD_MAX_CASES] cases."))
				return FALSE
			var/case_name = sanitizeSafe(tgui_input_text(user, "Name the new case.", "Detective Caseboard", max_length = MAX_NAME_LEN), MAX_NAME_LEN)
			if(!case_name)
				return FALSE
			var/case_color = tgui_input_list(user, "Choose a tab color.", "Detective Caseboard", case_colors)
			if(!(case_color in case_colors))
				return FALSE
			cases += new /datum/detective_board_case(case_name, case_color)
			current_case = length(cases)
			update_icon()
			return TRUE

		if("set_case")
			var/case_index = text2num(params["case"])
			if(case_index >= 1 && case_index <= length(cases))
				current_case = case_index
				update_icon()
				return TRUE

		if("remove_case")
			var/datum/detective_board_case/board_case = locate(params["case_ref"]) in cases
			if(!board_case)
				return FALSE
			while(length(board_case.evidence))
				var/datum/detective_board_evidence/evidence = board_case.evidence[1]
				remove_evidence_item(evidence, board_case, user)
			cases -= board_case
			qdel(board_case)
			current_case = length(cases) ? min(current_case, length(cases)) : 0
			update_icon()
			return TRUE

		if("rename_case")
			var/datum/detective_board_case/board_case = locate(params["case_ref"]) in cases
			if(!board_case)
				return FALSE
			var/new_name = sanitizeSafe(tgui_input_text(user, "Rename this case.", "Detective Caseboard", default = board_case.name, max_length = MAX_NAME_LEN), MAX_NAME_LEN)
			if(new_name)
				board_case.name = new_name
				return TRUE

		if("look_evidence")
			var/datum/detective_board_case/board_case = locate(params["case_ref"]) in cases
			var/datum/detective_board_evidence/evidence
			if(board_case)
				evidence = locate(params["evidence_ref"]) in board_case.evidence
			if(!evidence || !evidence.item || evidence.item.loc != src)
				return FALSE
			if(evidence.evidence_type == DETECTIVE_BOARD_EVIDENCE_PHOTO)
				var/obj/item/photo/photo = evidence.item
				photo.show(user)
			else if(evidence.evidence_type == DETECTIVE_BOARD_EVIDENCE_PAPER)
				var/obj/item/paper/paper = evidence.item
				paper.show_content(user)
			return TRUE

		if("remove_evidence")
			if(current_case < 1 || current_case > length(cases))
				return FALSE
			var/datum/detective_board_case/board_case = cases[current_case]
			var/datum/detective_board_evidence/evidence = locate(params["evidence_ref"]) in board_case.evidence
			if(evidence)
				remove_evidence_item(evidence, board_case, user)
				update_icon()
				return TRUE

		if("edit_evidence")
			if(current_case < 1 || current_case > length(cases))
				return FALSE
			var/datum/detective_board_case/board_case = cases[current_case]
			var/datum/detective_board_evidence/evidence = locate(params["evidence_ref"]) in board_case.evidence
			if(!evidence)
				return FALSE
			var/new_name = tgui_input_text(user, "Edit the evidence label.", "Detective Caseboard", default = evidence.name, max_length = MAX_NAME_LEN, encode = FALSE)
			if(isnull(new_name))
				return FALSE
			new_name = sanitizeSafe(new_name, MAX_NAME_LEN, FALSE)
			if(length(new_name))
				evidence.name = new_name
			var/new_description = tgui_input_text(user, "Edit the evidence description. Leave it empty for no description.", "Detective Caseboard", default = evidence.description, multiline = TRUE, max_length = 512, encode = FALSE)
			if(isnull(new_description))
				return TRUE
			evidence.description = sanitizeSafe(new_description, 512, FALSE)
			return TRUE

		if("add_note")
			if(current_case < 1 || current_case > length(cases))
				return FALSE
			var/datum/detective_board_case/board_case = cases[current_case]
			if(length(board_case.evidence) >= DETECTIVE_BOARD_MAX_EVIDENCE_PER_CASE)
				to_chat(user, SPAN_WARNING("This case cannot hold any more evidence cards."))
				return FALSE
			var/note_name = tgui_input_text(user, "Give the note a heading.", "Detective Caseboard", default = "Note", max_length = MAX_NAME_LEN, encode = FALSE)
			if(isnull(note_name))
				return FALSE
			note_name = sanitizeSafe(note_name, MAX_NAME_LEN, FALSE)
			if(!length(note_name))
				note_name = "Note"
			var/note_text = tgui_input_text(user, "Write your note.", "Detective Caseboard", default = "", multiline = TRUE, max_length = 512, encode = FALSE)
			if(isnull(note_text))
				note_text = ""
			note_text = sanitizeSafe(note_text, 512, FALSE)
			add_evidence_to_case(board_case, new /datum/detective_board_evidence(note_name, note_text, null, DETECTIVE_BOARD_EVIDENCE_NOTE), params["x"], params["y"])
			return TRUE

		if("add_held_evidence")
			if(current_case < 1 || current_case > length(cases))
				return FALSE
			var/obj/item/held_item = user.get_active_hand()
			if(!held_item)
				to_chat(user, SPAN_WARNING("You need to hold the item you want to reference in your active hand."))
				return FALSE
			var/datum/detective_board_case/board_case = cases[current_case]
			if(length(board_case.evidence) >= DETECTIVE_BOARD_MAX_EVIDENCE_PER_CASE)
				to_chat(user, SPAN_WARNING("This case cannot hold any more evidence cards."))
				return FALSE
			var/evidence_name = tgui_input_text(user, "Give the evidence card a label.", "Detective Caseboard", default = held_item.name, max_length = MAX_NAME_LEN, encode = FALSE)
			if(isnull(evidence_name))
				return FALSE
			evidence_name = sanitizeSafe(evidence_name, MAX_NAME_LEN, FALSE)
			if(!length(evidence_name))
				evidence_name = held_item.name
			var/evidence_description = tgui_input_text(user, "Describe the referenced item. The item itself will remain in your hand.", "Detective Caseboard", default = "", multiline = TRUE, max_length = 512, encode = FALSE)
			if(isnull(evidence_description))
				evidence_description = ""
			evidence_description = sanitizeSafe(evidence_description, 512, FALSE)
			if(QDELETED(held_item) || held_item != user.get_active_hand())
				return FALSE
			var/datum/detective_board_evidence/new_evidence = new(evidence_name, evidence_description, null, DETECTIVE_BOARD_EVIDENCE_ITEM)
			new_evidence.icon_data = icon2base64(getFlatIcon(held_item, no_anim = TRUE))
			add_evidence_to_case(board_case, new_evidence, params["x"], params["y"])
			return TRUE

		if("set_evidence_coords")
			var/datum/detective_board_case/board_case = locate(params["case_ref"]) in cases
			var/datum/detective_board_evidence/evidence
			if(board_case)
				evidence = locate(params["evidence_ref"]) in board_case.evidence
			if(evidence)
				evidence.x = clamp(text2num(params["rel_x"]), 0, DETECTIVE_BOARD_MAX_EVIDENCE_X)
				evidence.y = clamp(text2num(params["rel_y"]), 0, DETECTIVE_BOARD_MAX_EVIDENCE_Y)
				return TRUE

		if("add_connection")
			if(current_case < 1 || current_case > length(cases))
				return FALSE
			var/datum/detective_board_case/board_case = cases[current_case]
			var/datum/detective_board_evidence/from_evidence = locate(params["from_ref"]) in board_case.evidence
			var/datum/detective_board_evidence/to_evidence = locate(params["to_ref"]) in board_case.evidence
			var/string_color = params["color"]
			if(!(string_color in string_colors))
				string_color = "red"
			if(from_evidence && to_evidence && from_evidence != to_evidence && !(to_evidence in from_evidence.connections))
				from_evidence.connections += to_evidence
				to_evidence.connections += from_evidence
				from_evidence.connection_colors[REF(to_evidence)] = string_color
				to_evidence.connection_colors[REF(from_evidence)] = string_color
				return TRUE

		if("remove_connection")
			if(current_case < 1 || current_case > length(cases))
				return FALSE
			var/datum/detective_board_case/board_case = cases[current_case]
			var/datum/detective_board_evidence/from_evidence = locate(params["from_ref"]) in board_case.evidence
			var/datum/detective_board_evidence/to_evidence = locate(params["to_ref"]) in board_case.evidence
			if(from_evidence && to_evidence && (to_evidence in from_evidence.connections))
				from_evidence.connections -= to_evidence
				to_evidence.connections -= from_evidence
				from_evidence.connection_colors -= REF(to_evidence)
				to_evidence.connection_colors -= REF(from_evidence)
				return TRUE

	return FALSE

/obj/structure/noticeboard/caseboard/proc/pin_position(datum/detective_board_evidence/evidence)
	return list("x" = evidence.x + 15, "y" = evidence.y + 15)

/obj/structure/noticeboard/caseboard/proc/add_evidence_to_case(datum/detective_board_case/board_case, datum/detective_board_evidence/evidence, requested_x, requested_y)
	var/evidence_count = length(board_case.evidence)
	if(isnum(requested_x) && isnum(requested_y))
		evidence.x = clamp(requested_x, 0, DETECTIVE_BOARD_MAX_EVIDENCE_X)
		evidence.y = clamp(requested_y, 0, DETECTIVE_BOARD_MAX_EVIDENCE_Y)
	else
		// Items pinned outside the UI cannot know the viewport, so place them near the board's center.
		evidence.x = clamp((DETECTIVE_BOARD_MAX_EVIDENCE_X / 2) + ((evidence_count % 5) * 20), 0, DETECTIVE_BOARD_MAX_EVIDENCE_X)
		evidence.y = clamp((DETECTIVE_BOARD_MAX_EVIDENCE_Y / 2) + ((evidence_count % 5) * 20), 0, DETECTIVE_BOARD_MAX_EVIDENCE_Y)
	board_case.evidence += evidence

/obj/structure/noticeboard/caseboard/proc/remove_evidence_item(datum/detective_board_evidence/evidence, datum/detective_board_case/board_case, mob/user)
	if(!evidence || !board_case || !(evidence in board_case.evidence))
		return

	for(var/datum/detective_board_evidence/connected_evidence in evidence.connections)
		connected_evidence.connections -= evidence
		connected_evidence.connection_colors -= REF(evidence)

	var/obj/item/item = evidence.item
	if(item && item.loc == src)
		item.forceMove(get_turf(src))
		if(user)
			user.put_in_hands(item)
		notices = max(0, notices - 1)

	board_case.evidence -= evidence
	qdel(evidence)

/obj/structure/noticeboard/caseboard/update_icon()
	icon_state = "[base_icon][min(notices, notice_limit)]"

/obj/structure/noticeboard/caseboard/Destroy()
	for(var/obj/item/item in contents)
		item.forceMove(get_turf(src))
	QDEL_LIST(cases)
	return ..()

/datum/detective_board_evidence
	var/name = "Unlabelled evidence"
	var/description = "No description."
	var/evidence_type = DETECTIVE_BOARD_EVIDENCE_PAPER
	var/x = 0
	var/y = 0
	var/list/datum/detective_board_evidence/connections = list()
	/// Connection colors keyed by the other evidence datum's reference.
	var/list/connection_colors = list()
	var/obj/item/item
	/// Base64 icon snapshot used by non-consuming item evidence cards.
	var/icon_data

/datum/detective_board_evidence/New(evidence_name, evidence_description, obj/item/evidence_item, evidence_type_override)
	. = ..()
	name = evidence_name
	description = evidence_description
	item = evidence_item
	if(evidence_type_override)
		evidence_type = evidence_type_override
	else if(istype(evidence_item, /obj/item/photo))
		evidence_type = DETECTIVE_BOARD_EVIDENCE_PHOTO

/datum/detective_board_evidence/Destroy(force)
	connections = null
	connection_colors = null
	item = null
	icon_data = null
	return ..()

/datum/detective_board_case
	var/name = "Untitled Case"
	var/color = "red"
	var/list/datum/detective_board_evidence/evidence = list()

/datum/detective_board_case/New(case_name, case_color)
	. = ..()
	name = case_name
	color = case_color

/datum/detective_board_case/Destroy(force)
	QDEL_LIST(evidence)
	return ..()

#undef DETECTIVE_BOARD_EVIDENCE_PAPER
#undef DETECTIVE_BOARD_EVIDENCE_PHOTO
#undef DETECTIVE_BOARD_EVIDENCE_ITEM
#undef DETECTIVE_BOARD_EVIDENCE_NOTE
#undef DETECTIVE_BOARD_MAX_EVIDENCE_Y
#undef DETECTIVE_BOARD_MAX_EVIDENCE_X
#undef DETECTIVE_BOARD_MAX_EVIDENCE_PER_CASE
#undef DETECTIVE_BOARD_MAX_CASES
