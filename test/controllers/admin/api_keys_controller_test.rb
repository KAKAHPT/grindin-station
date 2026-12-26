# frozen_string_literal: true

require "test_helper"

module Admin
  class ApiKeysControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    setup do
      @admin = users(:admin_user)
      @organizer = event_organizers(:standard_organizer)
      @organizer.user.update!(handle: "coimbra-cup")
      sign_in(@admin)
    end

    test "nobody but a site admin sees it, and nobody while the module is off" do
      Features.settings = Features.settings.merge(api: false)
      get admin_api_keys_path

      assert_response :not_found
      Features.settings = nil
      delete session_path
      sign_in(@organizer.user)
      get "/admin/api"

      assert_response :not_found
    end

    test "a key for a name is shown once, in the answer, and never kept" do
      make name: "Internal test", site: "shop.example", ends_on: 5.days.from_now.to_date

      assert_response :success
      token = shown_token
      key = ApiKey.for(token)

      assert_equal ["Internal test", "https://shop.example", @admin], [key.name, key.site, key.created_by]
      assert_equal "no-store", response.headers["Cache-Control"]
      assert_select "turbo-stream[target=api_keys_list]", 1
      get admin_api_keys_path

      assert_not_includes response.body, token
      assert_select "[data-api-key='#{key.id}'] b", "Internal test"
      assert_not_includes AuditEvent.where(action: "api_key_created").sole.data.to_json, token
    end

    test "an organizer's @ gives them access: they make the key, the admin never sees it" do
      make name: "@Coimbra-Cup"

      assert_redirected_to admin_api_keys_path
      key = @organizer.reload.api_key

      assert_predicate key, :usable?
      assert_not_predicate key, :made?
      assert_equal ["api_given"], Notification.where(user: @organizer.user).pluck(:kind)
      token = key.make!
      make name: "@coimbra-cup"
      follow_redirect!

      assert_select "#notices", /already has access/
      assert ApiKey.for(token)
    end

    test "an @ of nobody, a bad site or a day gone by is refused with what was typed" do
      [[{ name: "@nobody-here" }, /No organizer has that @/], [{ name: "Shop", site: "my shop" }, /full web address/],
       [{ name: "Shop", ends_on: 1.day.ago.to_date }, /already past/], [{ name: " " }, /who it is for/]]
        .each do |fields, said|
          assert_no_difference("ApiKey.count") { make(**fields) }
          assert_response :unprocessable_content
          assert_select "[role=alert]", said
          assert_select "input[name='api_key[name]'][value=?]", fields[:name].strip if fields[:name].present?
        end
    end

    test "without Turbo no key is made that nobody would see" do
      assert_no_difference("ApiKey.count") { post admin_api_keys_path, params: { api_key: { name: "Shop" } } }
      assert_response :not_acceptable
    end

    test "taken away it stops at once, leaves the list and its organizer hears it" do
      key = ApiKey.give!(@organizer, by: @admin)
      token = key.make!
      delete admin_api_key_path(key)

      assert_redirected_to admin_api_keys_path
      assert_nil ApiKey.for(token)
      assert_equal ["api_taken"], Notification.where(user: @organizer.user).pluck(:kind)
      get admin_api_keys_path

      assert_select "[data-api-key]", 0
      delete admin_api_key_path(key)

      assert_response :not_found
    end

    test "the switch lets organizers ask, off at first" do
      get admin_api_keys_path

      assert_select "[data-api-asking] button[role=switch][aria-checked=false]", 1
      patch asking_admin_api_keys_path, params: { on: "true" }

      assert_predicate ApiKeys::Request, :open?
      patch asking_admin_api_keys_path, params: { on: "true" }

      assert_predicate ApiKeys::Request, :open?
      patch asking_admin_api_keys_path, params: { on: "false" }

      assert_not_predicate ApiKeys::Request, :open?
    end

    test "a request waits here and on the Overview until it is answered, and may be asked again 30 days after a no" do
      ask
      get admin_api_keys_path

      assert_select "[data-api-request]", /#{Regexp.escape(@organizer.name)}.*shop\.example.*Our tournaments/m
      get admin_root_path

      assert_select "[data-waiting-row=api_requests]", 1
      patch decline_admin_api_key_path(@organizer)

      assert_equal ["api_declined"], Notification.where(user: @organizer.user).pluck(:kind)
      assert_nil @organizer.reload.api_ask_text
      assert_not ask
      travel(31.days) { assert ask }
    end

    test "giving access keeps the site asked for; a second press changes nothing" do
      ask
      patch give_access_admin_api_key_path(@organizer)
      key = @organizer.reload.api_key

      assert_equal "https://shop.example", key.site
      assert_empty ApiKeys::Request.waiting
      token = key.make!
      patch give_access_admin_api_key_path(@organizer)

      assert ApiKey.for(token)
      assert_equal 1, Notification.where(user: @organizer.user, kind: "api_given").count
    end

    test "an old page gives no access: the request was answered, or its organizer is gone" do
      ask
      patch decline_admin_api_key_path(@organizer)
      patch give_access_admin_api_key_path(@organizer)
      follow_redirect!

      assert_select "#notices", /already answered/
      assert_nil @organizer.reload.api_key
      @organizer.update!(api_asked_at: Time.current)
      @organizer.user.update_columns(anonymized_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      patch give_access_admin_api_key_path(@organizer)

      assert_nil @organizer.reload.api_key
    end

    test "access given by the @ keeps the site asked for" do
      ask
      make name: "@coimbra-cup", site: ""

      assert_equal "https://shop.example", @organizer.reload.api_key.site
    end

    test "a key shows its last use, its week and its end" do
      key = ApiKey.create!(name: "Shop", ends_on: 1.day.ago.to_date)
      key.used!
      get admin_api_keys_path

      assert_select "[data-api-key='#{key.id}'] summary", /Today.*1.*Ended on/m
    end

    private

    def sign_in(user)
      user.update!(password: "password123")
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def make(**fields) = post(admin_api_keys_path, params: { api_key: fields }, as: :turbo_stream)

    def shown_token = response.body[/gs_[A-Za-z0-9]{32}/]

    def ask
      SiteSetting.set(ApiKeys::Request::SWITCH, true)
      ApiKeys::Request.new(@organizer.reload).ask!(site: "https://shop.example", text: "Our tournaments")
    end
  end
end
