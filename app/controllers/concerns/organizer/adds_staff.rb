# frozen_string_literal: true

module Organizer
  # Adding to an event's staff, on the tournament's Staff page and the league's Staff tab: the account picked by name,
  # or the one whose whole e-mail or @handle was typed.
  module AddsStaff
    private

    # The flash to redirect with.
    def add_to_staff(event)
      staff = new_staff(event)
      return { alert: t("flash.alert.staff_user_not_found") } unless staff.user
      return { alert: staff.errors.full_messages.to_sentence } unless staff.save

      Audit.record(:staff_added, subject: staff, event: event, user_id: staff.user_id, role: staff.role)
      Notify.create_for([staff.user_id], kind: "staff_added", subject: staff)
      { notice: t("flash.notice.staff_added", name: staff.user.name) }
    end

    # Picked by name, the owner does not know the e-mail: by_name keeps it hidden from them.
    def new_staff(event)
      form = params.expect(event_staff: %i[person person_id role])
      place = People::StaffPlace.new(event, current_user)
      event.event_staff.new(user: place.find(form[:person_id], form[:person]), role: form[:role],
                            by_name: form[:person_id].present? || !place.by_email?(form[:person]))
    end
  end
end
