# frozen_string_literal: true

require "test_helper"

# One drawing everywhere (owner, 2026-12-23): the mark in the pages (shared/_mark), the browser tab's icon and the five
# error pages, which are plain files no view reaches. The old G tile and departures board are gone.
class LogoTest < ActionDispatch::IntegrationTest
  MARK = Rails.root.join("app/views/shared/_mark.html.erb").read[/<path d="[^"]+"/]
  ERROR_PAGES = Rails.public_path.glob("{4*,500}.html")
  OLD = /gsl-flap|gsl-gear|gsl-station|gslogo|topbar-station|gearspin/

  test "the icon files and the error pages carry the pages' own drawing" do
    assert_predicate MARK, :present?
    assert_operator ERROR_PAGES.size, :>=, 5
    [Rails.root.join("app/assets/images/mark.svg"), Rails.public_path.join("icon.svg"), *ERROR_PAGES].each do |file|
      assert_equal [MARK], file.read.scan(/<path d="[^"]+"/), "#{file.basename} has another drawing"
    end
  end

  test "nothing of the old logo is left in the views, the styles or the scripts" do
    files = Rails.root.glob("app/{views,javascript,helpers,assets/tailwind}/**/*").select(&:file?)
    left = files.select { |file| file.read.match?(OLD) }
    assert_empty(left.map { |file| file.relative_path_from(Rails.root).to_s })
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
