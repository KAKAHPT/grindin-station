# frozen_string_literal: true

require "application_system_test_case"

# Adjust banner (owner, 2026-12-27): a banner with words fell under the person's name, and nobody could move it. The
# account's window shows the profile's own top; what is seen there is what the profile then shows.
class BannerAdjustTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  include ProfilePeople

  # The picture, the name and the avatar against the banner's box, in the profile's own pixels.
  PROFILE = <<~JS
    (() => {
      const scale = Number(document.querySelector(".bn-frame")?.style.getPropertyValue("--bn-scale") || 1);
      const box = (s) => document.querySelector(s).getBoundingClientRect(), cover = box(".pp-cover");
      const at = (r) => [r.left - cover.left, r.top - cover.top, r.width, r.height].map((n) => Math.round(n / scale));
      return { picture: at(box(".pp-cover img")), avatar: at(box(".pp-avatar")), name: at(box(".pp h1")).slice(0, 2) };
    })()
  JS

  setup do
    @user = profile_person("Rita Marques", country: "PT", bio: "Sculpting the cEDH Community")
    sign_in_as(@user)
  end

  test "a chosen picture opens the window; moved and zoomed, the profile shows the same on a computer" do
    visit account_path
    page.current_window.resize_to(1440, 900)
    fill_in "user[name]", with: "Typed, not saved"
    choose_banner
    assert_selector ".bn-views [data-view=wide][aria-pressed=true]"
    before = seen
    drag(0, 60)
    assert_operator seen["picture"][1], :>, before["picture"][1]
    zoom_to(1.5)
    drag(-80, -30)
    shown = seen
    save

    assert_selector "#notices [data-flash=bell_notice]", text: "Banner saved."
    assert_selector "[data-adjust-banner]"
    assert_field "user[name]", with: "Typed, not saved"
    assert_equal %w[key ratio wide], @user.reload.banner_position.keys.sort
    assert_equal "Rita Marques", @user.name

    visit profile_path(@user.handle)
    page.execute_script("document.documentElement.style.scrollbarGutter = 'auto'")
    assert_same_place shown
  end

  test "the phone is set apart, on a phone, and the computer keeps the automatic cut" do
    attach_banner(@user)
    use_phone_viewport(width: 390, height: 844)
    visit account_path(locale: :pt)
    adjust
    assert_selector ".bn-views [data-view=phone][aria-pressed=true]", text: "Telemóvel"
    # At first the picture is exactly as tall as the phone's box: it says why it does not go up.
    assert_text "Com mais zoom, move-se em todas as direções."
    zoom_to(1.6)
    assert_no_text "Com mais zoom"
    drag(20, -90)
    shown = seen
    click_button "Guardar banner"
    assert_no_selector "dialog#banner_adjust[open]"
    assert_selector "#notices", text: "Banner guardado."
    assert_equal %w[key phone ratio], @user.reload.banner_position.keys.sort

    visit profile_path(@user.handle)
    assert_same_place shown
    assert_selector ".pp-cover:not(.pp-crop-wide)"
  end

  test "an untouched banner opens as the profile shows it, and saving changes nothing" do
    attach_banner(@user)
    [[1440, 900, "wide"], [390, 844, "phone"]].each do |width, height, view|
      width < 640 ? use_phone_viewport(width: width, height: height) : page.current_window.resize_to(width, height)
      visit account_path
      adjust
      assert_selector ".bn-frame[data-view=#{view}]"
      shown = seen
      save
      assert_nil @user.reload.banner_position

      visit profile_path(@user.handle)
      profile = seen
      # The profile's box is filled by object-fit; the window draws the whole picture. The name and avatar agree.
      assert_in_delta shown["name"][1], profile["name"][1], 2, view
      assert_in_delta shown["avatar"][1], profile["avatar"][1], 2, view
    end
  end

  test "closing keeps nothing: the field is empty and the banner is the one there was" do
    attach_banner(@user)
    blob = @user.banner.blob
    visit account_path
    choose_banner
    find(".bn-x").click
    assert_no_selector "dialog#banner_adjust[open]"
    assert_selector "[data-banner-field] [data-file-field-target=name]", text: "No file chosen"
    assert_equal 0, page.evaluate_script("document.querySelector('[data-banner-field] input').files.length")

    choose_banner
    find(".bn-frame").send_keys(:escape)
    assert_no_selector "dialog#banner_adjust[open]"
    assert_equal blob, @user.reload.banner.blob
  end

  test "the arrow keys move it, and Enter in the account's fields saves the account, not the banner" do
    attach_banner(@user)
    page.current_window.resize_to(1440, 900)
    visit account_path
    adjust
    before = seen["picture"][1]
    find(".bn-frame").send_keys(:down, :down)
    assert_in_delta before + 20, seen["picture"][1], 2
    find(".bn-x").click

    fill_in "user[name]", with: "Rita M"
    find_field("user[name]").send_keys(:enter)
    assert_selector "#notices", text: "Account updated."
    assert_equal "Rita M", @user.reload.name
    assert_nil @user.banner_position
  end

  test "a file the browser cannot open stays in the field for the account's Save, which says why" do
    path = Rails.root.join("tmp/not-a-picture.jpg")
    File.write(path, "not a picture")
    visit account_path
    attach_file "user[banner]", path, make_visible: true
    assert_selector "[data-banner-field] [data-file-field-target=name]", text: "not-a-picture.jpg"
    assert_no_selector "dialog#banner_adjust[open]"
  end

  test "after a file the browser cannot open, Adjust banner moves the banner there and never sends that file" do
    attach_banner(@user)
    blob = @user.banner.blob
    path = Rails.root.join("tmp/not-a-picture.jpg")
    File.write(path, "not a picture")
    visit account_path
    attach_file "user[banner]", path, make_visible: true
    adjust
    find(".bn-x").click
    assert_selector "[data-banner-field] [data-file-field-target=name]", text: "not-a-picture.jpg"

    adjust
    zoom_to(1.4)
    save
    assert_selector "#notices", text: "Banner saved."
    assert_equal blob, @user.reload.banner.blob
    assert @user.banner_position
  end

  test "a picture given up is not sent with the next save" do
    attach_banner(@user)
    blob = @user.banner.blob
    visit account_path
    choose_banner
    # As a save that failed leaves it: the window's own field holds the picture too.
    page.execute_script(<<~JS)
      document.querySelector("#banner_adjust [name=banner]").files = document.querySelector("[name='user[banner]']").files;
    JS
    find(".bn-x").click
    adjust
    zoom_to(1.4)
    save
    assert_selector "#notices", text: "Banner saved."
    assert_equal blob, @user.reload.banner.blob
  end

  test "the window keeps its size when the picture starts to move, and shows the person's own wide screen" do
    attach_banner(@user)
    use_phone_viewport(width: 360, height: 560)
    visit account_path(locale: :pt)
    adjust
    height = page.evaluate_script("document.querySelector('.bn-frame').offsetHeight")
    drag(10, 0)
    assert_equal height, page.evaluate_script("document.querySelector('.bn-frame').offsetHeight")

    use_phone_viewport(width: 1800, height: 1000)
    visit account_path
    adjust
    assert_equal "1800px", page.evaluate_script("document.querySelector('.bn-frame').style.getPropertyValue('--bn-w')")
  end

  test "the window fits every screen, in the three languages" do
    attach_banner(@user)
    [[1280, 800, :en], [1024, 768, :es], [768, 1024, :pt], [844, 390, :pt], [390, 844, :es], [360, 640, :pt],
     [320, 568, :es]].each do |width, height, locale|
      use_phone_viewport(width: width, height: height)
      visit account_path(locale: locale)
      adjust
      BannerPosition::VIEWS.each do |view|
        find(".bn-views [data-view=#{view}]").click
        assert_equal [], page.evaluate_script(<<~JS), "#{width}x#{height} #{locale} #{view}"
          (() => {
            const dialog = document.querySelector("#banner_adjust"), all = dialog.getBoundingClientRect();
            const out = [...dialog.querySelectorAll(".bn-top, .bn-views, .bn-frame, .bn-hint, .bn-foot, .bn-foot *")]
              .filter((el) => { const r = el.getBoundingClientRect(); return r.right > all.right - 10 || r.left < all.left + 10; });
            if (all.left < 0 || all.right > innerWidth || all.top < 0 || all.bottom > innerHeight) out.push(dialog);
            if (dialog.scrollWidth > dialog.clientWidth) out.push(dialog);
            return out.map((el) => el.className || el.tagName);
          })()
        JS
      end
    end
  end

  private

  def choose_banner
    attach_file "user[banner]", file_fixture("cover2.jpg"), make_visible: true
    assert_selector "dialog#banner_adjust[open]"
  end

  def adjust
    find("[data-adjust-banner]").click
    assert_selector "dialog#banner_adjust[open]"
  end

  def save
    within("#banner_adjust") { click_button "Save banner" }
    assert_no_selector "dialog#banner_adjust[open]"
  end

  def seen = page.evaluate_script(PROFILE)

  def zoom_to(value)
    page.execute_script(<<~JS, value)
      const bar = document.querySelector("#banner_adjust input[type=range]");
      bar.value = arguments[0];
      bar.dispatchEvent(new Event("input", { bubbles: true }));
    JS
  end

  def drag(right, down)
    page.driver.browser.action.move_to(find(".bn-frame").native).click_and_hold.move_by(right, down).release.perform
  end

  def assert_same_place(shown)
    now = seen
    shown.each { |what, numbers| numbers.zip(now[what]) { |a, b| assert_in_delta a, b, 6, "#{what}: #{shown} #{now}" } }
  end
end
