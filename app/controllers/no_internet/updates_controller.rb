# frozen_string_literal: true

module NoInternet
  # The internet is back: the computer sends its log and how the tournament ended there (create), follows the work
  # (show) and passes on what the person pressed (update, "answer": one of the row's choices, or "check").
  class UpdatesController < DataController
    MAX_BYTES = 3.megabytes
    MAX_NESTING = 12
    ANSWERS = { "apply" => :apply!, "use_this_computer" => :use_this_computer!, "keep_site" => :keep_site!,
                "check" => :check_again }.freeze

    wrap_parameters false
    prepend_before_action :refuse_large, only: :create

    rate_limit to: 30, within: 10.minutes, only: :create, by: lambda {
      current_user&.id || request.remote_ip
    }, name: "send", with: LIMIT
    rate_limit to: 60, within: 10.minutes, only: :update, by: lambda {
      current_user&.id || request.remote_ip
    }, name: "answer", with: LIMIT
    rate_limit to: 300, within: 1.minute, only: :show, by: lambda {
      current_user&.id || request.remote_ip
    }, name: "follow", with: LIMIT

    rescue_from(Shape::Invalid) { |error| refuse(:invalid, :unprocessable_content, what: error.message) }
    rescue_from(Update::NotNow) { refuse(:not_now, :conflict, update: update_json(sent_update.reload)) }
    rescue_from(Hold::Taken) { refuse(:taken, :conflict, update: update_json(sent_update.reload)) }

    def show
      sent_update.revive
      render json: update_json(sent_update)
    end

    def create
      event = staffed_event
      raise ActiveRecord::RecordNotFound unless open?

      body = sent_body
      log = Log.new(body["log"], event_id: event.id)
      played = Played.new(body["played"], code: log.end)
      render json: update_json(Update.receive(event, log: log, played: played, by: current_user)), status: :accepted
    end

    def update
      raise ActiveRecord::RecordNotFound unless open?

      step = ANSWERS[params[:answer].to_s] or return refuse(:invalid, :unprocessable_content, what: "answer")
      sent_update.public_send(step, by: current_user)
      render json: update_json(sent_update)
    end

    private

    # Off, the module takes nothing new and writes nothing: only what a computer that still has the event brings back.
    def open? = NoInternet.on? || staffed_event.no_internet_held?

    def refuse_large
      refuse(:too_large, :content_too_large) if request.content_length.to_i > MAX_BYTES
    end

    # The body itself and not Rails' parameters, which are changed on the way in.
    def sent_body
      unless request.media_type == "application/json" && request.raw_post.bytesize <= MAX_BYTES
        raise Shape::Invalid,
              "body"
      end

      body = JSON.parse(request.raw_post, max_nesting: MAX_NESTING)
      raise Shape::Invalid, "body" unless body.is_a?(Hash) && body.keys.sort == %w[log played]

      body
    rescue JSON::ParserError
      raise Shape::Invalid, "body"
    end

    def sent_update
      @sent_update ||= staffed_event.then { |event| Update.find_by!(id: params.expect(:id), event_id: event.id) }
    end

    # working: ask again in a moment. taken_by: another computer that is running the event; no choices until an
    # organizer takes the event back.
    def update_json(update)
      { id: update.id, log_id: update.log_id, actions: update.actions_count, state: update.state,
        working: update.working?, choices: open? ? update.choices : [], taken_by: hold_json(update.taken_by),
        report: update.report }
    end
  end
end
