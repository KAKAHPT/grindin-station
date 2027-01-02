# frozen_string_literal: true

# A site admin opens Organizer mode on an event they do not work at, to see what its organizer sees when something goes
# wrong: every page, as the organizer has it, and nothing that changes the event. Whoever works at it keeps their role.
module AdminLook
  extend ActiveSupport::Concern

  included do
    helper_method :admin_look?, :public_page_opens?
  end

  private

  # Only the event the address names.
  def admin_look?
    return @admin_look if defined?(@admin_look)

    @admin_look = current_user.admin? && role_event.present? && current_user.staff_role_for(role_event).nil?
  end

  # A draft or canceled event has its public page only for who works at it.
  def public_page_opens?(event) = !(admin_look? && event.hidden_from_public?)

  def refuse_admin_changes
    only_look if admin_look? && !(request.get? || request.head?)
  end

  def only_look
    redirect_back_or_to [:organizer, role_event], alert: t("organizer.admin_look.only_look")
  end

  # The calls nobody answered in time leave the list as the staff opens it, never by who only looks.
  def expire_old_calls(event)
    event.judge_calls.stale.find_each(&:expire!) unless admin_look?
  end

  # Tournaments or leagues the viewer works at; for an admin who only looks, the one of the address.
  def within_reach(events) = admin_look? ? events.where(id: role_event.id) : events.staffed_by(current_user)
end
