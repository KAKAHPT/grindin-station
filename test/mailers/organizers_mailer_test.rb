# frozen_string_literal: true

require "test_helper"

class OrganizersMailerTest < ActionMailer::TestCase
  test "approved tells the user they can organise, with a link to /organizer" do
    user = users(:player_one)

    mail = OrganizersMailer.approved(user)

    assert_equal [user.email_address], mail.to
    assert_equal I18n.t("organizers_mailer.approved.subject"), mail.subject
    assert_includes mail.html_part.body.to_s, "http://example.com/organizer"
    assert_includes mail.text_part.body.to_s, "http://example.com/organizer"
  end

  test "the text written by the admin takes the place of the usual one, as typed, in the language chosen" do
    text = "Hola <b>Ana</b>,\n\nUna línea\ny otra."
    mail = I18n.with_locale(:es) { OrganizersMailer.approved(users(:player_one), text: text).message }

    assert_equal "Ya puedes organizar en Grindin Station", mail.subject
    html = Nokogiri::HTML(mail.html_part.decoded)

    assert_equal ["Hola <b>Ana</b>,", "Una línea\ny otra."], html.css("p").map(&:text)
    assert_equal 1, html.css("p br").size
    assert_equal "Abrir el área de organizador", html.at_css("a").text.strip
    assert_equal "#{text}\n\nhttp://example.com/organizer", mail.text_part.decoded.strip.delete("\r")
  end

  test "the usual text is the greeting and the news, and an answer reaches the site's contact" do
    user = users(:player_one)
    mail = OrganizersMailer.approved(user)

    assert_equal "Hi #{user.name},\n\nYour request was approved: you can now create and run events on Grindin Station.",
                 OrganizersMailer.approved_text(user)
    assert_includes mail.text_part.decoded.delete("\r"), OrganizersMailer.approved_text(user)
    assert_equal ["contact@grindinstation.gg"], mail.reply_to
  end
end
