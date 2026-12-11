# frozen_string_literal: true

require "test_helper"

# The share dialog's QR code (owner, 2026-12-11): drawn by the server for a page of this site only, never for an
# address elsewhere.
class ShareQrControllerTest < ActionDispatch::IntegrationTest
  test "a page of the site gets its QR code as a picture" do
    get share_qr_path(path: "/t/some-event")
    assert_response :success
    assert_equal "image/svg+xml", response.media_type
    assert_includes response.body, "<svg"
    assert_match(/public/, response.headers["Cache-Control"])
  end

  test "a table's link keeps its query and anchor" do
    get share_qr_path(path: "/t/some-event/pairings?round=2#pod_abc")
    assert_response :success
  end

  test "an address elsewhere is refused" do
    ["https://elsewhere.example/x", "//elsewhere.example/x", "/\\elsewhere.example", "", "t/no-slash",
     "/has space", "/#{'a' * 400}"].each do |path|
      get share_qr_path(path: path)
      assert_response :not_found, path
    end
    get share_qr_path
    assert_response :not_found
  end
end
