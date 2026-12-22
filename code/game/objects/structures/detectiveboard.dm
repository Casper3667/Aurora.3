#define DETECTIVE_BOARD_MAX_CASES 8
#define DETECTIVE_BOARD_MAX_EVIDENCE_PER_CASE 40
#define DETECTIVE_BOARD_MAX_REGIONS_PER_CASE 12
#define DETECTIVE_BOARD_MAX_LABELS_PER_CASE 20
#define DETECTIVE_BOARD_MAX_EVIDENCE_X 2600
#define DETECTIVE_BOARD_MAX_EVIDENCE_Y 2000
#define DETECTIVE_BOARD_MAX_REGION_WIDTH 1800
#define DETECTIVE_BOARD_MAX_REGION_HEIGHT 1400

#define DETECTIVE_BOARD_EVIDENCE_PHOTO "photo"
#define DETECTIVE_BOARD_EVIDENCE_PAPER "paper"
#define DETECTIVE_BOARD_EVIDENCE_ITEM "item"
#define DETECTIVE_BOARD_EVIDENCE_NOTE "note"
#define DETECTIVE_BOARD_LEGACY_SIZE_VERSION 1
#define DETECTIVE_BOARD_PERSISTENCE_VERSION 2
#define DETECTIVE_BOARD_PERSISTENCE_DAYS 30

GLOBAL_LIST_EMPTY_TYPED(persistent_caseboards, /obj/structure/noticeboard/caseboard)

/**
 * A notice board used to arrange papers and photographs into investigation cases.
 * Evidence can be moved around and connected with string through the TGUI.
 */
/obj/structure/noticeboard/caseboard
	name = "caseboard"
	desc = "A corkboard for arranging evidence and linking it together with red string."
	// Used only to clamp the board's icon state; physical evidence is limited per case.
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
	/// Curated colors offered for cards and organizational regions.
	var/static/list/board_colors = list("red", "orange", "yellow", "green", "blue", "violet")
	var/static/list/card_colors = list("default", "red", "orange", "yellow", "green", "blue", "violet")
	/// Stable persistence key. Mapped boards derive one from their map and coordinates when unset.
	var/persistence_id
	/// Set once the board is opened or otherwise interacted with, renewing its persistence at round end.
	var/persistence_dirty = FALSE

/obj/structure/noticeboard/caseboard/Initialize(mapload)
	// Do not call the parent implementation: ordinary noticeboards absorb loose papers
	// from their turf, but evidence needs a case and player-supplied metadata first.
	. = ..(FALSE)
	if(mapload && !persistence_id)
		persistence_id = "[SSatlas.current_map.path]:[x]:[y]:[z]"
	if(persistence_id)
		GLOB.persistent_caseboards |= src
		addtimer(CALLBACK(src, PROC_REF(load_persistent_contents)), 1, TIMER_STOPPABLE | TIMER_DELETE_ME)
	return .

/obj/structure/noticeboard/caseboard/get_persistence_hint()
	if(!persistence_id)
		return
	return persistence_hint(
		"This board's cases, evidence cards, paper contents, photographs, connections and layout remain available between rounds.",
		DETECTIVE_BOARD_PERSISTENCE_DAYS,
		expiration_description = "Opening or using the board renews its expiry when the round ends. Untouched boards expire [DETECTIVE_BOARD_PERSISTENCE_DAYS] days after their last save."
	)

/obj/structure/noticeboard/caseboard/mechanics_hints(mob/user, distance, is_adjacent)
	. += ..()
	. += "Click [src] to open its caseboard."
	. += "Use a <b>paper or photograph</b> on [src] to add it to the open case."
	. += "The interface can create notes or snapshot an item in your active hand without taking it."
	. += "Drag evidence by its card. Click a pin and then another evidence card to connect them."
	. += "Use the selection boxes on evidence to group several cards."

/obj/structure/noticeboard/caseboard/attack_hand(mob/user)
	. = ..()
	if(.)
		return
	ui_interact(user)

// The parent noticeboard exposes legacy browser links which do not know about
// cases or connections. All caseboard interactions must go through TGUI.
/obj/structure/noticeboard/caseboard/Topic(href, href_list)
	return

/obj/structure/noticeboard/caseboard/attackby(obj/item/attacking_item, mob/user)
	if(!istype(attacking_item, /obj/item/paper) && !istype(attacking_item, /obj/item/photo))
		return ..()
	mark_persistence_touched()

	if(!length(cases) || current_case < 1 || current_case > length(cases))
		to_chat(user, SPAN_WARNING("Create or select a case before adding evidence."))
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
	mark_persistence_touched()
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "DetectiveBoard", capitalize_first_letters(name), 1200, 800)
		ui.open()

/obj/structure/noticeboard/caseboard/ui_data(mob/user)
	var/list/data = list()
	var/list/data_cases = list()
	var/datum/detective_board_case/active_case
	if(current_case >= 1 && current_case <= length(cases))
		active_case = cases[current_case]

	for(var/datum/detective_board_case/board_case in cases)
		var/list/case_data = list(
			"ref" = REF(board_case),
			"name" = board_case.name,
			"color" = board_case.color,
		)
		var/list/evidence_data = list()
		var/list/case_connections = list()
		var/list/region_data = list()
		var/list/label_data = list()

		// Inactive tabs only need their metadata. Avoid sending every case's
		// paper contents and images again whenever someone moves a card.
		if(board_case != active_case)
			case_data["evidences"] = evidence_data
			case_data["connections"] = case_connections
			case_data["regions"] = region_data
			case_data["labels"] = label_data
			data_cases += list(case_data)
			continue

		var/list/evidence_indices = list()
		for(var/evidence_index in 1 to length(board_case.evidence))
			var/datum/detective_board_evidence/evidence = board_case.evidence[evidence_index]
			evidence_indices[REF(evidence)] = evidence_index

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
				"card_color" = evidence.card_color,
				"ruled_out" = evidence.ruled_out,
				"paper_collapsed" = evidence.paper_collapsed,
				"tag" = evidence.evidence_tag,
				"group_id" = evidence.group_id,
				"connections" = connection_refs,
			)

			if(evidence.evidence_type == DETECTIVE_BOARD_EVIDENCE_PHOTO)
				var/obj/item/photo/photo = evidence.item
				if(photo?.img)
					var/resource_name = "caseboard_photo_[photo.id].png"
					send_rsc(user, photo.img, resource_name)
					entry["photo_url"] = resource_name
				else if(evidence.icon_data)
					entry["photo_url"] = "data:image/png;base64,[evidence.icon_data]"
			else if(evidence.evidence_type == DETECTIVE_BOARD_EVIDENCE_PAPER)
				var/obj/item/paper/paper = evidence.item
				entry["text"] = paper.info
			else if(evidence.evidence_type == DETECTIVE_BOARD_EVIDENCE_ITEM)
				entry["icon_url"] = evidence.icon_data

			evidence_data += list(entry)

			for(var/datum/detective_board_evidence/connected_evidence in evidence.connections)
				if(evidence_indices[REF(evidence)] > evidence_indices[REF(connected_evidence)])
					continue
				var/connection_color = evidence.connection_colors[REF(connected_evidence)]
				var/connection_label = evidence.connection_labels[REF(connected_evidence)]
				if(!(connection_color in string_colors))
					connection_color = "red"
				case_connections += list(list(
					"color" = connection_color,
					"label" = connection_label,
					"from" = pin_position(evidence),
					"to" = pin_position(connected_evidence),
					"from_ref" = REF(evidence),
					"to_ref" = REF(connected_evidence),
				))

		for(var/datum/detective_board_region/region in board_case.regions)
			region_data += list(list(
				"ref" = REF(region),
				"name" = region.name,
				"color" = region.color,
				"x" = region.x,
				"y" = region.y,
				"width" = region.width,
				"height" = region.height,
			))

		for(var/datum/detective_board_label/board_label in board_case.labels)
			label_data += list(list(
				"ref" = REF(board_label),
				"text" = board_label.text,
				"color" = board_label.color,
				"x" = board_label.x,
				"y" = board_label.y,
			))

		case_data["evidences"] = evidence_data
		case_data["connections"] = case_connections
		case_data["regions"] = region_data
		case_data["labels"] = label_data
		data_cases += list(case_data)

	data["cases"] = data_cases
	data["current_case"] = current_case
	data["string_colors"] = string_colors
	data["board_colors"] = board_colors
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

		if("toggle_evidence_ruled_out", "toggle_paper_collapsed")
			var/datum/detective_board_case/board_case = locate(params["case_ref"]) in cases
			if(!board_case)
				return FALSE
			var/datum/detective_board_evidence/evidence = locate(params["evidence_ref"]) in board_case.evidence
			if(!evidence)
				return FALSE
			if(action == "toggle_evidence_ruled_out")
				evidence.ruled_out = !evidence.ruled_out
			else
				if(evidence.evidence_type != DETECTIVE_BOARD_EVIDENCE_PAPER)
					return FALSE
				evidence.paper_collapsed = !evidence.paper_collapsed
			mark_persistence_touched()
			return TRUE

		if("edit_evidence_color")
			if(current_case < 1 || current_case > length(cases))
				return FALSE
			var/datum/detective_board_case/board_case = cases[current_case]
			var/datum/detective_board_evidence/evidence = locate(params["evidence_ref"]) in board_case.evidence
			if(!evidence)
				return FALSE
			var/new_color = tgui_input_list(user, "Choose a card color.", "Evidence Appearance", card_colors, default = evidence.card_color)
			if(!(new_color in card_colors))
				return FALSE
			evidence.card_color = new_color
			return TRUE

		if("edit_evidence_tag")
			if(current_case < 1 || current_case > length(cases))
				return FALSE
			var/datum/detective_board_case/board_case = cases[current_case]
			var/datum/detective_board_evidence/evidence = locate(params["evidence_ref"]) in board_case.evidence
			if(!evidence)
				return FALSE
			var/new_tag = tgui_input_text(user, "Give this evidence a short tag, or leave it blank.", "Evidence Appearance", default = evidence.evidence_tag, max_length = 32, encode = FALSE)
			if(isnull(new_tag))
				return FALSE
			evidence.evidence_tag = sanitizeSafe(new_tag, 32, FALSE)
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
				var/new_x = clamp(text2num(params["rel_x"]), 0, DETECTIVE_BOARD_MAX_EVIDENCE_X)
				var/new_y = clamp(text2num(params["rel_y"]), 0, DETECTIVE_BOARD_MAX_EVIDENCE_Y)
				var/delta_x = new_x - evidence.x
				var/delta_y = new_y - evidence.y
				if(evidence.group_id)
					for(var/datum/detective_board_evidence/group_evidence in board_case.evidence)
						if(group_evidence.group_id == evidence.group_id)
							group_evidence.x = clamp(group_evidence.x + delta_x, 0, DETECTIVE_BOARD_MAX_EVIDENCE_X)
							group_evidence.y = clamp(group_evidence.y + delta_y, 0, DETECTIVE_BOARD_MAX_EVIDENCE_Y)
				else
					evidence.x = new_x
					evidence.y = new_y
				return TRUE

		if("group_evidence")
			if(current_case < 1 || current_case > length(cases))
				return FALSE
			var/datum/detective_board_case/board_case = cases[current_case]
			var/list/evidence_refs = splittext(params["evidence_refs"], ",")
			if(length(evidence_refs) < 2)
				return FALSE
			var/new_group_id = "group_[board_case.next_group_id++]"
			var/grouped = 0
			for(var/evidence_ref in evidence_refs)
				var/datum/detective_board_evidence/evidence = locate(evidence_ref) in board_case.evidence
				if(evidence)
					evidence.group_id = new_group_id
					grouped++
			return grouped >= 2

		if("ungroup_evidence")
			if(current_case < 1 || current_case > length(cases))
				return FALSE
			var/datum/detective_board_case/board_case = cases[current_case]
			var/list/evidence_refs = splittext(params["evidence_refs"], ",")
			for(var/evidence_ref in evidence_refs)
				var/datum/detective_board_evidence/evidence = locate(evidence_ref) in board_case.evidence
				if(evidence)
					evidence.group_id = null
			return TRUE

		if("add_region")
			if(current_case < 1 || current_case > length(cases))
				return FALSE
			var/datum/detective_board_case/board_case = cases[current_case]
			if(length(board_case.regions) >= DETECTIVE_BOARD_MAX_REGIONS_PER_CASE)
				return FALSE
			var/region_name = sanitizeSafe(tgui_input_text(user, "Name this region.", "Caseboard Region", default = "Region", max_length = MAX_NAME_LEN, encode = FALSE), MAX_NAME_LEN, FALSE)
			if(!region_name)
				return FALSE
			var/region_color = tgui_input_list(user, "Choose a region color.", "Caseboard Region", board_colors, default = "blue")
			if(!(region_color in board_colors))
				return FALSE
			var/datum/detective_board_region/region = new(region_name, region_color)
			region.x = clamp(text2num(params["x"]), 0, DETECTIVE_BOARD_MAX_EVIDENCE_X)
			region.y = clamp(text2num(params["y"]), 0, DETECTIVE_BOARD_MAX_EVIDENCE_Y)
			board_case.regions += region
			return TRUE

		if("edit_region")
			if(current_case < 1 || current_case > length(cases))
				return FALSE
			var/datum/detective_board_case/board_case = cases[current_case]
			var/datum/detective_board_region/region = locate(params["region_ref"]) in board_case.regions
			if(!region)
				return FALSE
			var/region_name = sanitizeSafe(tgui_input_text(user, "Rename this region.", "Caseboard Region", default = region.name, max_length = MAX_NAME_LEN, encode = FALSE), MAX_NAME_LEN, FALSE)
			if(!region_name)
				return FALSE
			var/region_color = tgui_input_list(user, "Choose a region color.", "Caseboard Region", board_colors, default = region.color)
			if(!(region_color in board_colors))
				return FALSE
			region.name = region_name
			region.color = region_color
			return TRUE

		if("set_region_geometry")
			if(current_case < 1 || current_case > length(cases))
				return FALSE
			var/datum/detective_board_case/board_case = cases[current_case]
			var/datum/detective_board_region/region = locate(params["region_ref"]) in board_case.regions
			if(region)
				region.x = clamp(text2num(params["x"]), 0, DETECTIVE_BOARD_MAX_EVIDENCE_X)
				region.y = clamp(text2num(params["y"]), 0, DETECTIVE_BOARD_MAX_EVIDENCE_Y)
				region.width = clamp(text2num(params["width"]), 180, DETECTIVE_BOARD_MAX_REGION_WIDTH)
				region.height = clamp(text2num(params["height"]), 120, DETECTIVE_BOARD_MAX_REGION_HEIGHT)
				return TRUE

		if("remove_region")
			if(current_case < 1 || current_case > length(cases))
				return FALSE
			var/datum/detective_board_case/board_case = cases[current_case]
			var/datum/detective_board_region/region = locate(params["region_ref"]) in board_case.regions
			if(region)
				board_case.regions -= region
				qdel(region)
				return TRUE

		if("add_section_label")
			if(current_case < 1 || current_case > length(cases))
				return FALSE
			var/datum/detective_board_case/board_case = cases[current_case]
			if(length(board_case.labels) >= DETECTIVE_BOARD_MAX_LABELS_PER_CASE)
				return FALSE
			var/label_text = sanitizeSafe(tgui_input_text(user, "Enter a section heading.", "Caseboard Heading", max_length = MAX_NAME_LEN, encode = FALSE), MAX_NAME_LEN, FALSE)
			if(!label_text)
				return FALSE
			var/label_color = tgui_input_list(user, "Choose a heading color.", "Caseboard Heading", board_colors, default = "red")
			if(!(label_color in board_colors))
				return FALSE
			var/datum/detective_board_label/board_label = new(label_text, label_color)
			board_label.x = clamp(text2num(params["x"]), 0, DETECTIVE_BOARD_MAX_EVIDENCE_X)
			board_label.y = clamp(text2num(params["y"]), 0, DETECTIVE_BOARD_MAX_EVIDENCE_Y)
			board_case.labels += board_label
			return TRUE

		if("edit_section_label")
			if(current_case < 1 || current_case > length(cases))
				return FALSE
			var/datum/detective_board_case/board_case = cases[current_case]
			var/datum/detective_board_label/board_label = locate(params["label_ref"]) in board_case.labels
			if(!board_label)
				return FALSE
			var/label_text = sanitizeSafe(tgui_input_text(user, "Edit this section heading.", "Caseboard Heading", default = board_label.text, max_length = MAX_NAME_LEN, encode = FALSE), MAX_NAME_LEN, FALSE)
			if(!label_text)
				return FALSE
			var/label_color = tgui_input_list(user, "Choose a heading color.", "Caseboard Heading", board_colors, default = board_label.color)
			if(!(label_color in board_colors))
				return FALSE
			board_label.text = label_text
			board_label.color = label_color
			return TRUE

		if("set_section_label_coords")
			if(current_case < 1 || current_case > length(cases))
				return FALSE
			var/datum/detective_board_case/board_case = cases[current_case]
			var/datum/detective_board_label/board_label = locate(params["label_ref"]) in board_case.labels
			if(board_label)
				board_label.x = clamp(text2num(params["x"]), 0, DETECTIVE_BOARD_MAX_EVIDENCE_X)
				board_label.y = clamp(text2num(params["y"]), 0, DETECTIVE_BOARD_MAX_EVIDENCE_Y)
				return TRUE

		if("remove_section_label")
			if(current_case < 1 || current_case > length(cases))
				return FALSE
			var/datum/detective_board_case/board_case = cases[current_case]
			var/datum/detective_board_label/board_label = locate(params["label_ref"]) in board_case.labels
			if(board_label)
				board_case.labels -= board_label
				qdel(board_label)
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
				from_evidence.connection_labels -= REF(to_evidence)
				to_evidence.connection_labels -= REF(from_evidence)
				return TRUE

		if("edit_connection_label")
			if(current_case < 1 || current_case > length(cases))
				return FALSE
			var/datum/detective_board_case/board_case = cases[current_case]
			var/datum/detective_board_evidence/from_evidence = locate(params["from_ref"]) in board_case.evidence
			var/datum/detective_board_evidence/to_evidence = locate(params["to_ref"]) in board_case.evidence
			if(!from_evidence || !to_evidence || !(to_evidence in from_evidence.connections))
				return FALSE
			var/current_label = from_evidence.connection_labels[REF(to_evidence)]
			var/new_label = tgui_input_text(user, "Describe this connection, or leave it blank for no label.", "Connection Label", default = current_label, max_length = 64, encode = FALSE)
			if(isnull(new_label))
				return FALSE
			new_label = sanitizeSafe(new_label, 64, FALSE)
			if(length(new_label))
				from_evidence.connection_labels[REF(to_evidence)] = new_label
				to_evidence.connection_labels[REF(from_evidence)] = new_label
			else
				from_evidence.connection_labels -= REF(to_evidence)
				to_evidence.connection_labels -= REF(from_evidence)
			return TRUE

	return FALSE

/obj/structure/noticeboard/caseboard/proc/mark_persistence_touched()
	if(persistence_id)
		persistence_dirty = TRUE

/obj/structure/noticeboard/caseboard/proc/serialize_persistent_contents()
	var/list/serialized_cases = list()
	for(var/datum/detective_board_case/board_case in cases)
		var/list/serialized_evidence = list()
		var/list/evidence_indices = list()
		var/list/serialized_connections = list()
		var/list/serialized_regions = list()
		var/list/serialized_labels = list()

		for(var/datum/detective_board_evidence/evidence in board_case.evidence)
			evidence_indices[REF(evidence)] = length(serialized_evidence) + 1
			var/stored_type = evidence.evidence_type
			var/stored_icon = evidence.icon_data
			var/paper_name
			var/paper_text
			var/photo_name
			var/photo_description
			var/photo_size
			var/photo_scribble
			var/photo_time_taken
			var/photo_location_taken
			var/photo_taken_by
			var/photo_caption
			var/photo_save_data
			if(evidence.evidence_type == DETECTIVE_BOARD_EVIDENCE_PAPER)
				var/obj/item/paper/paper = evidence.item
				if(paper)
					paper_name = paper.name
					paper_text = paper.info
			else if(evidence.evidence_type == DETECTIVE_BOARD_EVIDENCE_PHOTO)
				// Keep a single photo frame. Encoding the source icon directly exports its
				// complete DMI sprite sheet, which browsers render as a grid of thumbnails.
				var/obj/item/photo/photo = evidence.item
				if(photo?.img)
					var/icon/photo_frame = icon(photo.img, "", SOUTH, 1)
					stored_icon = icon2base64(photo_frame)
					var/savefile/photo_save = get_dummy_savefile()
					WRITE_FILE(photo_save["photo"], photo_frame)
					photo_save_data = photo_save.ExportText("/")
					photo_name = photo.name
					photo_description = photo.picture_desc
					photo_size = photo.photo_size
					photo_scribble = photo.scribble
					photo_time_taken = photo.time_taken
					photo_location_taken = photo.location_taken
					photo_taken_by = photo.taken_by
					photo_caption = photo.caption

			serialized_evidence += list(list(
				"name" = evidence.name,
				"description" = evidence.description,
				"type" = stored_type,
				"x" = evidence.x,
				"y" = evidence.y,
				"card_color" = evidence.card_color,
				"ruled_out" = evidence.ruled_out,
				"paper_collapsed" = evidence.paper_collapsed,
				"tag" = evidence.evidence_tag,
				"group_id" = evidence.group_id,
				"icon_data" = stored_icon,
				"paper_name" = paper_name,
				"paper_text" = paper_text,
				"photo_name" = photo_name,
				"photo_description" = photo_description,
				"photo_size" = photo_size,
				"photo_scribble" = photo_scribble,
				"photo_time_taken" = photo_time_taken,
				"photo_location_taken" = photo_location_taken,
				"photo_taken_by" = photo_taken_by,
				"photo_caption" = photo_caption,
				"photo_save_data" = photo_save_data,
			))

		for(var/evidence_index = 1 to length(board_case.evidence))
			var/datum/detective_board_evidence/evidence = board_case.evidence[evidence_index]
			for(var/datum/detective_board_evidence/connected_evidence in evidence.connections)
				var/connected_index = evidence_indices[REF(connected_evidence)]
				if(connected_index <= evidence_index)
					continue
				serialized_connections += list(list(
					"from" = evidence_index,
					"to" = connected_index,
					"color" = evidence.connection_colors[REF(connected_evidence)],
					"label" = evidence.connection_labels[REF(connected_evidence)],
				))

		for(var/datum/detective_board_region/region in board_case.regions)
			serialized_regions += list(list(
				"name" = region.name,
				"color" = region.color,
				"x" = region.x,
				"y" = region.y,
				"width" = region.width,
				"height" = region.height,
			))

		for(var/datum/detective_board_label/board_label in board_case.labels)
			serialized_labels += list(list(
				"text" = board_label.text,
				"color" = board_label.color,
				"x" = board_label.x,
				"y" = board_label.y,
			))

		serialized_cases += list(list(
			"name" = board_case.name,
			"color" = board_case.color,
			"next_group_id" = board_case.next_group_id,
			"evidence" = serialized_evidence,
			"connections" = serialized_connections,
			"regions" = serialized_regions,
			"labels" = serialized_labels,
		))

	return list(
		"version" = DETECTIVE_BOARD_PERSISTENCE_VERSION,
		"current_case" = current_case,
		"cases" = serialized_cases,
	)

/obj/structure/noticeboard/caseboard/proc/load_persistent_contents()
	if(!SSpersistence.init_success || !SSpersistence.map_supports_persistence || !persistence_id)
		return
	var/datum/persistent_generic/stored_board = SSpersistence.genericLoad(/singleton/persistent_type/generic/caseboard, persistence_id, TRUE)
	if(!stored_board || !islist(stored_board.content))
		return
	var/list/content = stored_board.content
	var/persistence_version = content["version"]
	if(!(persistence_version in list(DETECTIVE_BOARD_LEGACY_SIZE_VERSION, DETECTIVE_BOARD_PERSISTENCE_VERSION)) || !islist(content["cases"]))
		return
	var/coordinate_scale = persistence_version == DETECTIVE_BOARD_LEGACY_SIZE_VERSION ? 2 : 1

	var/list/saved_cases = content["cases"]
	for(var/list/saved_case in saved_cases)
		if(length(cases) >= DETECTIVE_BOARD_MAX_CASES || !islist(saved_case))
			break
		var/case_name = sanitizeSafe(saved_case["name"], MAX_NAME_LEN, FALSE)
		if(!length(case_name))
			case_name = "Untitled Case"
		var/case_color = saved_case["color"]
		if(!(case_color in case_colors))
			case_color = "red"
		var/datum/detective_board_case/board_case = new(case_name, case_color)
		if(isnum(saved_case["next_group_id"]))
			board_case.next_group_id = max(1, saved_case["next_group_id"])
		cases += board_case

		var/list/saved_evidence_list = saved_case["evidence"]
		if(islist(saved_evidence_list))
			for(var/list/saved_evidence in saved_evidence_list)
				if(length(board_case.evidence) >= DETECTIVE_BOARD_MAX_EVIDENCE_PER_CASE || !islist(saved_evidence))
					break
				var/evidence_name = sanitizeSafe(saved_evidence["name"], MAX_NAME_LEN, FALSE)
				if(!length(evidence_name))
					evidence_name = "Unlabelled evidence"
				var/evidence_description = sanitizeSafe(saved_evidence["description"], 512, FALSE)
				if(isnull(evidence_description))
					evidence_description = ""
				var/evidence_type = saved_evidence["type"]
				if(!(evidence_type in list(DETECTIVE_BOARD_EVIDENCE_PHOTO, DETECTIVE_BOARD_EVIDENCE_PAPER, DETECTIVE_BOARD_EVIDENCE_ITEM, DETECTIVE_BOARD_EVIDENCE_NOTE)))
					evidence_type = DETECTIVE_BOARD_EVIDENCE_NOTE

				var/obj/item/evidence_item
				if(evidence_type == DETECTIVE_BOARD_EVIDENCE_PHOTO && length(saved_evidence["photo_save_data"]))
					try
						var/savefile/photo_save = get_dummy_savefile()
						photo_save.ImportText("/", saved_evidence["photo_save_data"])
						var/icon/photo_image
						photo_save["photo"] >> photo_image
						if(isicon(photo_image))
							var/obj/item/photo/photo = new(src)
							var/photo_name = sanitizeSafe(saved_evidence["photo_name"], MAX_NAME_LEN, FALSE)
							if(length(photo_name))
								photo.name = photo_name
							photo.picture_desc = sanitizeSafe(saved_evidence["photo_description"], 512, FALSE)
							photo.photo_size = isnum(saved_evidence["photo_size"]) ? clamp(saved_evidence["photo_size"], 1, 7) : 3
							photo.scribble = sanitizeSafe(saved_evidence["photo_scribble"], 128, FALSE)
							photo.time_taken = sanitizeSafe(saved_evidence["photo_time_taken"], 64, FALSE)
							photo.location_taken = sanitizeSafe(saved_evidence["photo_location_taken"], 128, FALSE)
							photo.taken_by = sanitizeSafe(saved_evidence["photo_taken_by"], MAX_NAME_LEN, FALSE)
							photo.caption = sanitizeSafe(saved_evidence["photo_caption"], MAX_NAME_LEN, FALSE)
							photo.img = photo_image

							var/icon/small_image = icon(photo_image)
							var/icon/tiny_image = icon(photo_image)
							var/icon/photo_item_icon = icon('icons/obj/bureaucracy.dmi', "photo")
							var/icon/photo_tiny_icon = icon('icons/obj/bureaucracy.dmi', "photo")
							small_image.Scale(8, 8)
							tiny_image.Scale(4, 4)
							photo_item_icon.Blend(small_image, ICON_OVERLAY, 10, 13)
							photo_tiny_icon.Blend(tiny_image, ICON_OVERLAY, 12, 19)
							photo.icon = photo_item_icon
							photo.tiny = photo_tiny_icon
							evidence_item = photo
							notices++
					catch
						// Keep the visual-only card below if legacy or malformed icon data cannot be restored.
				else if(evidence_type == DETECTIVE_BOARD_EVIDENCE_PAPER)
					var/obj/item/paper/paper = new(src)
					var/paper_name = sanitizeSafe(saved_evidence["paper_name"], MAX_NAME_LEN, FALSE)
					if(!length(paper_name))
						paper_name = evidence_name
					paper.set_content(paper_name, saved_evidence["paper_text"], adddefaultfont = FALSE)
					evidence_item = paper
					notices++

				var/datum/detective_board_evidence/evidence = new(evidence_name, evidence_description, evidence_item, evidence_type)
				evidence.x = clamp(saved_evidence["x"] * coordinate_scale, 0, DETECTIVE_BOARD_MAX_EVIDENCE_X)
				evidence.y = clamp(saved_evidence["y"] * coordinate_scale, 0, DETECTIVE_BOARD_MAX_EVIDENCE_Y)
				var/evidence_color = saved_evidence["card_color"]
				if(evidence_color in card_colors)
					evidence.card_color = evidence_color
				evidence.evidence_tag = sanitizeSafe(saved_evidence["tag"], 32, FALSE)
				evidence.group_id = saved_evidence["group_id"]
				evidence.ruled_out = !!saved_evidence["ruled_out"]
				if(!isnull(saved_evidence["paper_collapsed"]))
					evidence.paper_collapsed = !!saved_evidence["paper_collapsed"]
				if(evidence_type == DETECTIVE_BOARD_EVIDENCE_PHOTO || evidence_type == DETECTIVE_BOARD_EVIDENCE_ITEM)
					evidence.icon_data = saved_evidence["icon_data"]
				board_case.evidence += evidence

		var/list/saved_connections = saved_case["connections"]
		if(islist(saved_connections))
			for(var/list/saved_connection in saved_connections)
				if(!islist(saved_connection))
					continue
				var/from_index = saved_connection["from"]
				var/to_index = saved_connection["to"]
				if(!isnum(from_index) || !isnum(to_index) || from_index < 1 || to_index < 1 || from_index > length(board_case.evidence) || to_index > length(board_case.evidence) || from_index == to_index)
					continue
				var/datum/detective_board_evidence/from_evidence = board_case.evidence[from_index]
				var/datum/detective_board_evidence/to_evidence = board_case.evidence[to_index]
				if(to_evidence in from_evidence.connections)
					continue
				from_evidence.connections += to_evidence
				to_evidence.connections += from_evidence
				var/connection_color = saved_connection["color"]
				if(!(connection_color in string_colors))
					connection_color = "red"
				from_evidence.connection_colors[REF(to_evidence)] = connection_color
				to_evidence.connection_colors[REF(from_evidence)] = connection_color
				var/connection_label = sanitizeSafe(saved_connection["label"], 64, FALSE)
				if(length(connection_label))
					from_evidence.connection_labels[REF(to_evidence)] = connection_label
					to_evidence.connection_labels[REF(from_evidence)] = connection_label

		var/list/saved_regions = saved_case["regions"]
		if(islist(saved_regions))
			for(var/list/saved_region in saved_regions)
				if(length(board_case.regions) >= DETECTIVE_BOARD_MAX_REGIONS_PER_CASE || !islist(saved_region))
					break
				var/region_name = sanitizeSafe(saved_region["name"], MAX_NAME_LEN, FALSE)
				if(!length(region_name))
					region_name = "Region"
				var/region_color = saved_region["color"]
				if(!(region_color in board_colors))
					region_color = "blue"
				var/datum/detective_board_region/region = new(region_name, region_color)
				region.x = clamp(saved_region["x"] * coordinate_scale, 0, DETECTIVE_BOARD_MAX_EVIDENCE_X)
				region.y = clamp(saved_region["y"] * coordinate_scale, 0, DETECTIVE_BOARD_MAX_EVIDENCE_Y)
				region.width = clamp(saved_region["width"] * coordinate_scale, 180, DETECTIVE_BOARD_MAX_REGION_WIDTH)
				region.height = clamp(saved_region["height"] * coordinate_scale, 120, DETECTIVE_BOARD_MAX_REGION_HEIGHT)
				board_case.regions += region

		var/list/saved_labels = saved_case["labels"]
		if(islist(saved_labels))
			for(var/list/saved_label in saved_labels)
				if(length(board_case.labels) >= DETECTIVE_BOARD_MAX_LABELS_PER_CASE || !islist(saved_label))
					break
				var/label_text = sanitizeSafe(saved_label["text"], MAX_NAME_LEN, FALSE)
				if(!length(label_text))
					continue
				var/label_color = saved_label["color"]
				if(!(label_color in board_colors))
					label_color = "red"
				var/datum/detective_board_label/board_label = new(label_text, label_color)
				board_label.x = clamp(saved_label["x"] * coordinate_scale, 0, DETECTIVE_BOARD_MAX_EVIDENCE_X)
				board_label.y = clamp(saved_label["y"] * coordinate_scale, 0, DETECTIVE_BOARD_MAX_EVIDENCE_Y)
				board_case.labels += board_label

	if(length(cases))
		var/saved_current_case = content["current_case"]
		current_case = isnum(saved_current_case) ? clamp(saved_current_case, 1, length(cases)) : 1
	update_icon()

/singleton/persistent_type/generic/caseboard/finalization_hook()
	for(var/obj/structure/noticeboard/caseboard/board in GLOB.persistent_caseboards)
		if(QDELETED(board) || !board.persistence_id || !board.persistence_dirty)
			continue
		SSpersistence.genericSave(/singleton/persistent_type/generic/caseboard, board.serialize_persistent_contents(), board.persistence_id, DETECTIVE_BOARD_PERSISTENCE_DAYS)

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
		connected_evidence.connection_labels -= REF(evidence)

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
	GLOB.persistent_caseboards -= src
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
	/// Connection labels keyed by the other evidence datum's reference.
	var/list/connection_labels = list()
	var/card_color = "default"
	/// A reversible visual mark; ruled-out cards retain their evidence and connections.
	var/ruled_out = FALSE
	/// Show a bounded paper preview instead of its full contents on the board.
	var/paper_collapsed = TRUE
	var/evidence_tag = ""
	var/group_id
	var/obj/item/item
	/// Base64 icon snapshot used by non-consuming item cards and persisted photos.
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
	connection_labels = null
	item = null
	icon_data = null
	return ..()

/datum/detective_board_case
	var/name = "Untitled Case"
	var/color = "red"
	var/list/datum/detective_board_evidence/evidence = list()
	var/list/datum/detective_board_region/regions = list()
	var/list/datum/detective_board_label/labels = list()
	var/next_group_id = 1

/datum/detective_board_case/New(case_name, case_color)
	. = ..()
	name = case_name
	color = case_color

/datum/detective_board_case/Destroy(force)
	QDEL_LIST(evidence)
	QDEL_LIST(regions)
	QDEL_LIST(labels)
	return ..()

/datum/detective_board_region
	var/name = "Region"
	var/color = "blue"
	var/x = 0
	var/y = 0
	var/width = 400
	var/height = 260

/datum/detective_board_region/New(region_name, region_color)
	. = ..()
	name = region_name
	color = region_color

/datum/detective_board_label
	var/text = "Heading"
	var/color = "red"
	var/x = 0
	var/y = 0

/datum/detective_board_label/New(label_text, label_color)
	. = ..()
	text = label_text
	color = label_color

#undef DETECTIVE_BOARD_EVIDENCE_PAPER
#undef DETECTIVE_BOARD_EVIDENCE_PHOTO
#undef DETECTIVE_BOARD_EVIDENCE_ITEM
#undef DETECTIVE_BOARD_EVIDENCE_NOTE
#undef DETECTIVE_BOARD_PERSISTENCE_DAYS
#undef DETECTIVE_BOARD_PERSISTENCE_VERSION
#undef DETECTIVE_BOARD_LEGACY_SIZE_VERSION
#undef DETECTIVE_BOARD_MAX_REGION_HEIGHT
#undef DETECTIVE_BOARD_MAX_REGION_WIDTH
#undef DETECTIVE_BOARD_MAX_EVIDENCE_Y
#undef DETECTIVE_BOARD_MAX_EVIDENCE_X
#undef DETECTIVE_BOARD_MAX_EVIDENCE_PER_CASE
#undef DETECTIVE_BOARD_MAX_LABELS_PER_CASE
#undef DETECTIVE_BOARD_MAX_REGIONS_PER_CASE
#undef DETECTIVE_BOARD_MAX_CASES
