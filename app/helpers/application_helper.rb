# frozen_string_literal: true

module ApplicationHelper
  RESULT_BASE = "inline-flex items-center font-medium"
  RESULT_CLASSES = {
    Advance => "#{RESULT_BASE} text-ok",
    Win => "#{RESULT_BASE} text-ok",
    Penalty => "#{RESULT_BASE} text-danger",
    Loss => "#{RESULT_BASE} text-muted",
    Eliminated => "#{RESULT_BASE} text-muted line-through",
    Draw => "#{RESULT_BASE} text-warn"
  }.freeze

  RESULT_ICONS = {
    Advance => "fast-forward",
    Win => "medal",
    Penalty => "gavel",
    Loss => "smiley-nervous",
    Eliminated => "smiley-x-eyes",
    Draw => "handshake"
  }.freeze

  def result_indicator(pod:, player:)
    result = pod.current_results.find { |r| r.event_participant_id == player.id }
    if result.instance_of?(Advance) && pod.present?
      tag.span(class: RESULT_CLASSES[Win]) do
        concat icon(pod.round.last_single_elimination_round? ? "trophy" : "medal", class: "me-2")
        concat truncate(player.name)
      end
    else
      result_badge(result, player)
    end
  end

  def result_badge(result, player)
    tag.span(class: RESULT_CLASSES[result.class]) do
      concat icon(RESULT_ICONS[result.class], class: "me-2")
      concat truncate(player.name)
    end
  end

  # Phosphor light icon from the local sprite (app/assets/images/icons.svg), sized to the font like
  # the old icon font; a w-*/h-* class in options[:class] overrides the size.
  def icon(name, options = nil)
    css_classes = options&.dig(:class)
    tag.svg(tag.use(href: "#{asset_path('icons.svg')}##{name}"),
            class: "inline-block size-[1em] shrink-0 align-[-0.125em] #{css_classes}".strip,
            fill: "currentColor", "aria-hidden": "true")
  end

  # Links between modal-style pages stay inside the modal frame when the page is in it, else navigate normally.
  def modal_nav_data
    turbo_frame_request_id == "modal" ? { turbo_frame: "modal" } : {}
  end

  # By controller, not by address: the public /organizers list starts with the same letters as /organizer.
  def organizer_mode? = controller_path.start_with?("organizer/")

  def admin_mode?
    controller_path.start_with?("admin/")
  end

  # The user menu's Organizer mode line. On a public page: the organizer page of the tournament or league in view when
  # the viewer works it, else the dashboard. In Organizer mode: back to the same route in the public namespace.
  def organizer_path_builder
    return public_twin_path if organizer_mode?

    event = organizer_entry_event
    locale = params[:locale].presence
    return organizer_root_path(locale: locale) unless event && current_user&.staff_role_for(event)

    event.is_a?(League) ? organizer_league_path(event, locale: locale) : organizer_tournament_path(event, locale: locale)
  end

  # The tournament or league the public page shows: /t/:slug (and its play pages), /tournaments/:id, /leagues/:id and
  # the pages nested under them. Only path parameters are read, never the query string.
  def organizer_entry_event
    path = request.path_parameters
    return Event.find_by(slug: path[:slug]) if controller_path.start_with?("play/")
    return Tournament.find_by(id: path[:tournament_id]) if path[:tournament_id]
    return League.find_by(id: path[:league_id]) if path[:league_id]

    { "tournaments" => Tournament, "leagues" => League }[controller_path]&.find_by(id: path[:id])
  end

  # The same route in the public namespace, built from the path parameters only. The query string is never handed to
  # url_for: keys such as host, protocol or script_name would steer the link to another origin.
  def public_twin_path
    route = request.path_parameters.except(:controller, :action, :format).to_h.symbolize_keys
    route[:locale] = params[:locale] if params[:locale].present?
    url_for(route.merge(controller: "/#{controller_path.delete_prefix('organizer/')}", action: params[:action], only_path: true))
  rescue ActionController::UrlGenerationError
    url_for(:tournaments)
  end

  # The body style that hands .mosaic-bg its picture (the upright card mosaic).
  # Organizer mode and the admin area (every /organizer and /admin page): cards, lines and small print use lighter greys.
  def organizer_pages? = controller_path.start_with?("organizer/", "admin/")

  def mosaic_style = "--mosaic: url('#{image_path('mosaic.jpg')}')"

  def modal_form_for(record, options = {}, &block)
    options[:builder] = ModalFormBuilder
    form_for(record, options, &block)
  end
end
