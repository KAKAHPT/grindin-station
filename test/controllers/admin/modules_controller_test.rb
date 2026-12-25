# frozen_string_literal: true

require "test_helper"

module Admin
  class ModulesControllerTest < ActionDispatch::IntegrationTest
    def sign_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    test "lists every module with its state and the file default" do
      sign_in users(:admin_user)
      get admin_modules_path

      assert_response :success
      Features::NAMES.each { |name| assert_select "tr[data-module='#{name}']", count: 1 }
      %w[en pt es].each do |locale|
        get admin_modules_path(locale: locale)
        assert_no_match(/translation_missing/, response.body, locale)
      end
    end

    test "turning a module off hides it at once, audits it, with one press of its switch" do
      sign_in users(:admin_user)
      get admin_modules_path
      assert_select "tr[data-module='circuits'] button.switch[role=switch][aria-checked=true][aria-label=Circuits]", 1
      assert_select "tr[data-module='circuits'] form[data-turbo-confirm]", 0

      patch admin_module_path(:circuits), params: { on: "false" }

      assert_redirected_to admin_modules_path
      assert_equal "false", SiteSetting.get("module.circuits")
      audit = AuditEvent.recent.first
      assert_equal ["module_switched", users(:admin_user), { "module" => "circuits", "on" => false }],
                   [audit.action, audit.actor_user, audit.data]

      get circuits_path
      assert_response :not_found
    end

    test "turning a module on shows it at once" do
      SiteSetting.set("module.circuits", false)
      sign_in users(:admin_user)

      patch admin_module_path(:circuits), params: { on: "true" }

      assert_equal "true", SiteSetting.get("module.circuits")
      get circuits_path
      assert_response :success
    end

    test "an unknown module is not found and changes nothing" do
      sign_in users(:admin_user)

      patch admin_module_path("tournaments"), params: { on: "false" }

      assert_response :not_found
      assert_nil SiteSetting.get("module.tournaments")
    end

    test "only admins reach the page" do
      sign_in users(:player_one)
      get admin_modules_path
      assert_response :not_found

      patch admin_module_path(:circuits), params: { on: "false" }
      assert_response :not_found
      assert_nil SiteSetting.get("module.circuits")
    end
  end
end
