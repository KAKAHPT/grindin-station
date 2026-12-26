# frozen_string_literal: true

module Admin
  # Admin → API (owner, 2026-12-26): whether organizers can ask for a key on the site, who asks, the keys, and making
  # one. A key made here for a name is shown once, in the answer to the press; one for an organizer (their @) is made by
  # them, on Organizer mode → API, and no admin sees it.
  class ApiKeysController < BaseController
    include ShownOnce

    before_action :needs_turbo, only: :create

    def index
      @form = ApiKey.new
      load_page
    end

    def create
      @form = ApiKey.new(params.expect(api_key: %i[name site ends_on]).merge(created_by: current_user))
      return refuse(:name, :no_organizer) if for_organizer? && organizer.nil?
      return refuse(:ends_on, :past) if @form.ended?
      return refuse unless @form.valid?

      for_organizer? ? give : make
    end

    # Taken away for good: a new one is another key.
    def destroy
      key = ApiKey.in_use.find(params.expect(:id))
      key.take!
      Audit.record("api_key_taken", subject: key, name: key.name)
      tell_taken(key.event_organizer) if key.event_organizer
      redirect_to admin_api_keys_path, notice: t("api_keys.admin.taken", name: key.name)
    end

    def asking
      on = params[:on] == "true"
      SiteSetting.set(ApiKeys::Request::SWITCH, on)
      Audit.record("api_asking_switched", on: on)
      redirect_to admin_api_keys_path
    end

    def give_access
      given = ApiKeys::Request.new(asker).answer!(by: current_user)
      redirect_to admin_api_keys_path, **said(given, "given")
    end

    def decline
      declined = ApiKeys::Request.new(asker).decline!
      redirect_to admin_api_keys_path, **said(declined, "declined")
    end

    private

    # A press on an old page, or two admins at once: the request had its answer.
    def said(done, word)
      done ? { notice: t("api_keys.admin.#{word}", name: asker.name) } : { alert: t("api_keys.admin.answered") }
    end

    def asker = @asker ||= EventOrganizer.find(params.expect(:id))

    def tell_taken(organizer)
      Notify.create_for([organizer.user_id], kind: "api_taken", subject: organizer)
    end

    # "@coimbra-cup" is the organizer with that @; anything else is only a name.
    def for_organizer? = @form.name.to_s.start_with?("@")

    def organizer
      return @organizer if defined?(@organizer)

      @organizer = User.find_by(handle: @form.name.delete_prefix("@").downcase)&.event_organizer
      @organizer = nil unless @organizer&.reachable?
      @organizer
    end

    def give
      given = ApiKeys::Request.new(organizer).give!(by: current_user, site: @form.site, ends_on: @form.ends_on)
      redirect_to admin_api_keys_path,
                  notice: t(given ? "api_keys.admin.given" : "api_keys.admin.has_one", name: organizer.name)
    end

    def make
      @form.save!
      token = @form.make!
      Audit.record("api_key_created", subject: @form, name: @form.name)
      name = @form.name
      @form = ApiKey.new
      load_page
      show_once token, title: t("api_keys.made.title", name: name), refresh: ["api_keys_list", "admin/api_keys/list"]
    end

    def refuse(field = nil, error = nil)
      @form.errors.add(field, error) if field
      load_page
      render :index, formats: :html, status: :unprocessable_content
    end

    def load_page
      @requests = ApiKeys::Request.waiting.includes(:user).to_a
      @keys = ApiKey.in_use.includes(event_organizer: :user).order(created_at: :desc).to_a
      @uses = ApiKey.uses_in_a_week(@keys)
    end
  end
end
