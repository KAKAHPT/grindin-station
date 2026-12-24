# frozen_string_literal: true

module NoInternet
  # "A computer is running this event", set by the computer (JSON: laptop, and the number of the hold it had) or by a
  # button on a phone, and "Take the event back". The buttons are plain forms: they get a page with a sentence.
  class HoldsController < DataController
    rate_limit to: 60, within: 1.minute, by: -> { current_user&.id || request.remote_ip }, with: LIMIT

    # The computer has it already, or another one, or somebody took it back.
    rescue_from(Hold::Taken) { refused(:taken) }
    rescue_from(Hold::TakenBack) { refused(:taken_back) }
    rescue_from(Hold::NotAllowed) { refused(:not_running) }

    def create
      hold = Hold.take(staffed_event, by: current_user, laptop: laptop, number: number)
      answer(:held) { { hold: hold_json(hold) } }
    end

    # The organizers of the event, or a site admin.
    def destroy
      event =
        find_event do |found|
          found.is_a?(Tournament) && (current_user.admin? || current_user.staff_role_for(found) == "organizer")
        end
      Hold.take_back(event, by: current_user)
      answer(:taken_back) { { hold: nil } }
    end

    private

    def laptop
      id = params[:laptop].presence or return
      raise ActionController::BadRequest, "laptop" unless id.is_a?(String) && id.match?(Shape::UUID)

      id
    end

    def number = params[:number].to_s[/\A\d{1,6}\z/]&.to_i

    def answer(notice)
      json? ? render(json: yield) : redirect_back_or_to(organizer_root_path, notice: t("no_internet.notices.#{notice}"))
    end

    def refused(error)
      return redirect_back_or_to(organizer_root_path, alert: t("no_internet.errors.#{error}")) unless json?

      refuse(error, :conflict, hold: hold_json(Hold.standing.find_by(event_id: params[:event_id])))
    end
  end
end
