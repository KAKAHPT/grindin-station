# frozen_string_literal: true

require "test_helper"

# An organizer's own name, logo and banner, each falling back to the person's when blank.
class EventOrganizerBrandTest < ActiveSupport::TestCase
  setup { @organizer = event_organizers(:standard_organizer) }

  def upload(name, type = "image/jpeg")
    { io: Rails.root.join("test/fixtures/files", name).open, filename: name, content_type: type }
  end

  test "the name is the organizer's own, else the person's" do
    assert_equal @organizer.user.name, @organizer.name

    @organizer.update!(name: "  Coimbra Cup  ")
    assert_equal "Coimbra Cup", @organizer.reload.name

    @organizer.update!(name: "")
    assert_nil @organizer.reload[:name]
    assert_equal @organizer.user.name, @organizer.name
  end

  test "a name longer than 80 characters is refused" do
    @organizer.name = "x" * 81
    assert_not @organizer.valid?
    assert @organizer.errors.added?(:name, :too_long, count: 80)
  end

  test "picture and cover are the organizer's logo and banner, else the person's photo and banner" do
    assert_not @organizer.picture.attached?
    @organizer.user.avatar.attach(upload("cover1.jpg"))
    @organizer.user.banner.attach(upload("cover2.jpg"))
    assert_equal @organizer.user.avatar.blob, @organizer.picture.blob
    assert_equal @organizer.user.banner.blob, @organizer.cover.blob

    @organizer.logo.attach(upload("cover3.jpg"))
    @organizer.banner.attach(upload("cover4.jpg"))
    assert_equal @organizer.logo.blob, @organizer.picture.blob
    assert_equal @organizer.banner.blob, @organizer.cover.blob
  end

  test "logo and banner must be images" do
    @organizer.logo.attach(upload("not-an-image.txt", "text/plain"))
    assert_not @organizer.valid?
    assert @organizer.errors.added?(:logo, :content_type)
  end
end
