# frozen_string_literal: true

require "application_system_test_case"

# Edit banner (2026-12-27): a banner with words fell under the person's name, and nobody could move it. The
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
    use_phone_viewport(width: 1440, height: 900) # exactly: a scrollbar that takes room makes the page narrower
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
      use_phone_viewport(width: width, height: height)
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
    assert_equal [0, 0], page.evaluate_script(<<~JS)
      ["[data-banner-field] input", "#banner_adjust [name=banner]"].map((one) => document.querySelector(one).files.length)
    JS

    choose_banner
    find(".bn-frame").send_keys(:escape)
    assert_no_selector "dialog#banner_adjust[open]"
    assert_equal blob, @user.reload.banner.blob
  end

  test "the arrow keys move it, and Enter in the account's fields saves the account, not the banner" do
    attach_banner(@user)
    use_phone_viewport(width: 1440, height: 900)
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

  test "a file the browser cannot open is said so, and the window goes on with the picture it has" do
    visit account_path
    choose(not_a_picture)
    assert_selector "[data-banner-field] [role=status]", text: "This picture could not be opened."
    assert_no_selector "dialog#banner_adjust[open]"

    choose_banner
    assert_no_selector "[data-banner-field] [role=status]"
    shown = seen
    choose(not_a_picture)
    assert_selector "#banner_adjust_error", text: "This picture could not be opened."
    assert_equal shown, seen
    find(".bn-x").click
    assert_no_selector "[data-banner-field] [role=status]"
    choose_banner
    save
    assert_selector "#notices", text: "Banner saved."
    assert_equal "cover2.jpg", @user.reload.banner.filename.to_s
  end

  test "Change picture, in the window, takes another picture for the banner there is" do
    attach_banner(@user)
    visit account_path
    adjust
    page.execute_script(<<~JS)
      document.querySelector("[data-banner-field] input").addEventListener("click", (event) => {
        event.preventDefault();
        window.asked = true;
      });
    JS
    find("[data-change-banner]").click
    assert page.evaluate_script("window.asked"), "opens the file picker"
    choose(file_fixture("cover1.jpg"))
    assert_selector "#banner_adjust img[data-banner-adjust-target=image][src^='blob:']"
    assert page.evaluate_async_script(<<~JS), "the new picture is on show"
      const image = document.querySelector("#banner_adjust [data-banner-adjust-target=image]");
      image.decode().then(() => setTimeout(() => arguments[0](true)));
    JS
    zoom_to(1.4)
    save
    assert_selector "#notices", text: "Banner saved."
    assert_equal "cover1.jpg", @user.reload.banner.filename.to_s
    assert_in_delta 1.4, @user.banner_position.dig("wide", "zoom")
  end

  test "a picture given up is not sent with the next save" do
    attach_banner(@user)
    blob = @user.banner.blob
    visit account_path
    choose_banner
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
            const out = [...dialog.querySelectorAll(".bn-top, .bn-bar, .bn-bar *, .bn-frame, .bn-hint, .bn-foot, .bn-foot *")]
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

  def choose(path) = find("[data-banner-field] input[type=file]", visible: :all).attach_file(path)

  def not_a_picture
    Rails.root.join("tmp/not-a-picture.jpg").tap { |path| File.write(path, "not a picture") }
  end

  def choose_banner
    choose(file_fixture("cover2.jpg"))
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
