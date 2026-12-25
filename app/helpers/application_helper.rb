# frozen_string_literal: true

module ApplicationHelper
  # One way to write a percentage (owner, 2026-12-25): 98.8% in English, 98,8% in Portuguese and Spanish, no ".0".
  def percent(value) = "#{number_with_precision(value, precision: 1, strip_insignificant_zeros: true)}%"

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
      tag.span(class: RESULT_CLASSES[Win], data: { result_mark: true }) do
        concat icon(pod.round.last_single_elimination_round? ? "trophy" : "medal", class: "size-4 me-2")
        concat short_player_name(player)
      end
    else
      result_badge(result, player)
    end
  end

  # Without a result the name stands alone: an empty slot for the mark pushed the name right of the commander under it
  # (owner, 2026-12-14). The mark is 16 px plus 8 px, which the commander line repeats (.sx-cmd after [data-result-mark]).
  def result_badge(result, player)
    return tag.span(short_player_name(player)) if result.nil?

    tag.span(class: RESULT_CLASSES[result.class], data: { result_mark: true }) do
      concat icon(RESULT_ICONS[result.class], class: "size-4 me-2")
      concat short_player_name(player)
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

  # The user menu's Organizer mode line: always the dashboard (its left menu leads to each event's organizer page),
  # from public pages and from inside Organizer mode alike; it never jumps between an event's public and organizer
  # pages (owner's decision, 2026-12-04).
  def organizer_path_builder = organizer_root_path(locale: params[:locale].presence)

  # The body style that hands .mosaic-bg its picture (the upright card mosaic).
  # Organizer mode and the admin area (every /organizer and /admin page): cards, lines and small print use lighter greys.
  def organizer_pages? = controller_path.start_with?("organizer/", "admin/")

  def mosaic_style = "--mosaic: url('#{image_path('mosaic.jpg')}')"

  def modal_form_for(record, options = {}, &block)
    options[:builder] = ModalFormBuilder
    form_for(record, options, &block)
  end
end
