# frozen_string_literal: true

require "test_helper"
require "active_storage/vips"

# Pictures have a limit of pixels, read from the file's header, on every model with pictures.
class PictureLimitsTest < ActiveSupport::TestCase
  PROBLEMS = %i[too_many_pixels content_type too_big].freeze

  def png(width, height) = Vips::Image.black(width, height).pngsave_buffer(interlace: true)
  def jpeg(width, height) = Vips::Image.black(width, height).jpegsave_buffer

  def file(bytes, type = "image/png")
    { io: StringIO.new(bytes), filename: "a.#{type.split('/').last}", content_type: type }
  end

  setup { @user = users(:player_one) }

  test "a picture of a few kilobytes and 144 megapixels is refused, with its reason, and nothing is stored" do
    bomb = png(12_000, 12_000)
    assert_operator bomb.bytesize, :<, 200.kilobytes

    assert_not @user.update(avatar: file(bomb))
    assert_equal [:too_many_pixels], @user.errors.details[:avatar].pluck(:error)
    I18n.available_locales.each do |locale|
      I18n.with_locale(locale) { assert_no_match(/translation missing/i, @user.errors.full_messages.to_sentence) }
    end
    assert_not @user.reload.avatar.attached?
  end

  test "a progressive JPEG, opened whole, has a lower limit: a photo editor's 24 megapixels pass, 50 do not" do
    progressive = ->(width, height) { Vips::Image.black(width, height).jpegsave_buffer(interlace: true) }
    assert_not @user.update(banner: file(progressive.call(7100, 7100), "image/jpeg"))
    assert_equal [:too_many_pixels], @user.errors.details[:banner].pluck(:error)
    assert @user.update(banner: file(progressive.call(6000, 4000), "image/jpeg")),
           @user.errors.full_messages.to_sentence
  end

  test "every picture field says why in the three languages, also for an unreadable file" do
    records = [@user, events(:medium_tournament), event_organizers(:standard_organizer), Circuit.new,
               Euro::Championship.new, Euro::Article.new]
    I18n.available_locales.product(records).each do |locale, record|
      I18n.with_locale(locale) do
        record.class.attachment_reflections.each_key do |field|
          PROBLEMS.each { |problem| record.errors.add(field, problem) }
        end
        assert_no_match(/translation missing/i, record.errors.full_messages.to_sentence, "#{record.class} #{locale}")
      end
    end
  end

  test "a phone's photos pass: 24 and 48 megapixel JPEGs and a 12 megapixel PNG" do
    [file(jpeg(4284, 5712), "image/jpeg"), file(jpeg(8064, 6048), "image/jpeg"), file(png(4032, 3024))].each do |photo|
      assert @user.update(banner: photo), @user.errors.full_messages.to_sentence
    end
  end

  test "every other picture field is held to the same limit" do
    bomb = png(12_000, 12_000)
    {
      event_organizers(:standard_organizer) => %i[logo banner],
      events(:medium_tournament) => %i[cover],
      Circuit.create!(name: "Limits", event_organizer: event_organizers(:standard_organizer)) => %i[banner],
      Euro::Championship.current => %i[logo banner],
      Euro::Article.new(title: "News", body: "Text") => %i[cover]
    }.each do |record, fields|
      fields.each do |field|
        record.public_send("#{field}=", file(bomb))
        record.valid?
        assert_includes record.errors.details[field].pluck(:error), :too_many_pixels, "#{record.class} #{field}"
      end
    end

    championship = Euro::Championship.current.reload
    championship.photos.attach([file(png(100, 100)), file(bomb)])
    assert_includes championship.errors.details[:photos].pluck(:error), :too_many_pixels
  end

  test "a file that only says it is a picture is refused" do
    assert_not @user.update(avatar: file("\xFF\xD8\xFFnot a picture".b, "image/jpeg"))
    assert_equal [:content_type], @user.errors.details[:avatar].pluck(:error)
  end

  test "a stored picture is not opened again when the account is saved" do
    @user.update!(avatar: file(png(100, 100)))
    @user.reload.name = "Renamed"
    assert_empty @user.send(:new_pictures, :avatar)
    assert @user.save
  end
end
