# frozen_string_literal: true

require "test_helper"

# One drawing everywhere (a folded band of metal): the mark in the pages (shared/_mark), the
# browser tab's icon and the five error pages, which are plain files no view reaches. The old G tile and
# departures board are gone.
class LogoTest < ActionDispatch::IntegrationTest
  # The shapes and the greys of a drawing, whatever its gradients are called.
  DRAWING = ->(text) { text.scan(/ d="([^"]+)"|stop-color="([^"]+)"/).flatten.compact }
  MARK = DRAWING.call(Rails.root.join("app/views/shared/_mark.html.erb").read)
  ERROR_PAGES = Rails.public_path.glob("{4*,500}.html")
  OLD = /gsl-flap|gsl-gear|gsl-station|gslogo|topbar-station|gearspin/

  test "the icon files and the error pages carry the pages' own drawing" do
    assert_operator MARK.size, :>, 20
    assert_operator ERROR_PAGES.size, :>=, 5
    [Rails.root.join("app/assets/images/mark.svg"), Rails.public_path.join("icon.svg"), *ERROR_PAGES].each do |file|
      assert_equal MARK, DRAWING.call(file.read), "#{file.basename} has another drawing"
    end
  end

  # A page holds several marks and one may be hidden (the phone's drawer): each paints from its own gradients, or the
  # shown ones would lose their colour with it. The plain grey after each url is what shows if a gradient is missing.
  test "every mark of a page has its own gradients, and a plain grey behind each" do
    get root_path
    ids = css_select("svg.gsm linearGradient").pluck("id")
    assert_operator css_select("svg.gsm").size, :>=, 3
    assert_predicate ids, :any?
    assert_equal ids.uniq, ids
    css_select("svg.gsm").each do |mark|
      own = mark.css("linearGradient").pluck("id")
      painted = mark.css("path").pluck("fill").grep(/url/)
      assert_equal own.sort, painted.map { |fill| fill[/url\(#(.+?)\)/, 1] }.sort
      assert(painted.all? { |fill| fill.match?(/\) (#\h{6}|none)\z/) })
    end
  end

  # The sign-in card opens over a page drawn before it, and a table arrives by itself when a round starts: numbered from
  # one again, their marks would take the names of the page's own.
  test "the marks that reach a page later have names of their own" do
    get new_session_path, headers: { "Turbo-Frame" => "modal" }
    ids = css_select("svg.gsm linearGradient").pluck("id")
    assert_predicate ids, :any?
    assert(ids.all? { |id| id.start_with?("gsm-sign-in-") }, ids.inspect)

    table = ApplicationController.render(partial: "shared/live_counter", locals: { key: "pod-7", players: [] })
    assert_equal ["gsm-pod-7"], table.scan(/linearGradient id="(gsm-pod-7|gsm\d+)-/).flatten.uniq
  end

  test "nothing of the old logo is left in the views, the styles or the scripts" do
    files = Rails.root.glob("app/{views,javascript,helpers,assets/tailwind}/**/*").select(&:file?)
    left = files.select { |file| file.read.match?(OLD) }
    assert_empty(left.map { |file| file.relative_path_from(Rails.root).to_s })
  end

  # grind · in · station: the two letters in the middle are heavier, wherever the name stands under the mark.
  test "the name under the mark has its middle heavier, and still reads as one word" do
    get root_path
    names = css_select(".gsl-name")
    assert_operator names.size, :>=, 2
    names.each do |name|
      assert_equal "grindinstation.gg", name.text
      assert_equal ["in"], name.css("b").map(&:text)
    end
    assert_includes Rails.root.join("app/javascript/stream/screens.js").read, "grind<b>in</b>station.gg"
  end

  # A mail app may paint a dark mail light: the picture brings its own dark ground, or the white logo would vanish.
  test "the e-mails' logo is opaque, on the mail's own dark ground" do
    picture = Vips::Image.new_from_file(Rails.public_path.join("logo-mail.png").to_s)
    assert_not picture.has_alpha?
    assert_equal [17, 19, 21], picture.getpoint(0, 0).map(&:to_i)
  end

  test "an e-mail names the logo with the file's version, so a mail service does not keep the old one" do
    mail = ConfirmationsMailer.confirm(users(:player_one))
    body = mail.html_part&.decoded || mail.body.decoded
    assert_includes body, %(/logo-mail.png?v=#{ApplicationMailer::LOGO_VERSION}")
  end
end
