# frozen_string_literal: true

# What the site's own question (app/javascript/ask.js) says and how it is answered.
module AskHelper
  # A button whose question is answered by holding the yes button down until it fills: only what is truly serious
  # (owner, 2026-12-28: Delete account and Cancel event). words: what that button says.
  def ask_hold(words) = { ask_hold: true, ask_yes: words }

  # The event by its name and how many players hear about it.
  def cancel_event_question(event)
    t("organizer.settings.cancel_confirm", name: event.name_in_database,
                                           count: Events::Control.told_when_canceled(event, by: current_user).size)
  end
end
