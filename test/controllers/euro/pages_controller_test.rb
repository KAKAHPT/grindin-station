# frozen_string_literal: true

require "test_helper"

module Euro
  class PagesControllerTest < ActionDispatch::IntegrationTest
    teardown { Features.settings = nil }

    test "the page opens for a visitor and the top bar links to it" do
      get euro_path

      assert_response :success
      assert_select ".topbar-links a[href^='/euro']", text: "European Championship"
    end

    test "with the module off the page is not found and nothing links to it" do
      Features.settings = Features.launch

      get "/euro"
      assert_response :not_found

      get "/"
      assert_select "a[href^='/euro']", count: 0
    end
  end
end
