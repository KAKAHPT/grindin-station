# frozen_string_literal: true

# The save button of an event (2026-12-09): a round bookmark that keeps the event in the Saved tab of
# /my-events and lets the bell tell the player when few places are left or the date is announced. Pressed (filled)
# once saved; for a visitor a link to sign in. The wrapper [data-save-event] is what SavedEventsController redraws;
# where it sits is up to the element around it.
module SaveHelper
  BOOKMARK = "M7 3.5h10a1 1 0 0 1 1 1v16l-6-4-6 4v-16a1 1 0 0 1 1-1z"

  def save_button(event, saved: nil)
    saved = saved_event_ids.include?(event.id) if saved.nil?
    label = t(saved ? "saves.saved" : "saves.save")
    tag.div(save_control(event, saved, label), class: "save-wrap", data: { save_event: event.id })
  end

  # The viewer's saved event ids, read once per page.
  def saved_event_ids
    @saved_event_ids ||= authenticated? ? current_user.saved_events.pluck(:event_id).to_set : Set.new
  end

  private

  # Shown only at the foot of the registration card (.act-row, CSS), where aria-pressed picks one of the two: both are
  # there, so the word turns at the tap and the button keeps its width.
  def save_words
    tag.span(safe_join([tag.span(t("saves.save")), tag.span(t("saves.saved"))]), class: "save-words",
                                                                                 "aria-hidden": "true")
  end

  def save_control(event, saved, label)
    svg = tag.svg(tag.path(d: BOOKMARK), viewBox: "0 0 24 24", fill: "none", stroke: "currentColor",
                                         "stroke-width": 1.8, "stroke-linejoin": "round", "aria-hidden": "true")
    common = { class: "save-btn", title: label, "aria-label": label }
    svg += save_words
    return link_to(svg, sign_in_path, **common) unless authenticated?

    button_to(event_save_path(event, locale: params[:locale]), method: saved ? :delete : :post,
                                                               "aria-pressed": saved.to_s, **common) { svg }
  end
end
