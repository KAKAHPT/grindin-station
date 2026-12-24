# frozen_string_literal: true

# Refuses an uploaded picture with too many pixels: its size in bytes does not tell how large it opens. Only the header
# of a file just uploaded is read (milliseconds, no pixels), so pictures already stored are never checked again.
#
#   validate :avatar_type_and_size
#   limits_pixels_of :avatar
module PictureLimits
  extend ActiveSupport::Concern

  # A phone's largest JPEG (48-50 megapixels) passes: it is read in strips. A progressive JPEG (a photo editor's
  # export), a PNG and a WebP are opened whole, so their limits are lower.
  MAX_PIXELS = { jpeg: 50_500_000, progressive: 25_000_000, other: 20_000_000 }.freeze

  class_methods do
    # After the checks of type and size in bytes: a picture they refused is not opened.
    def limits_pixels_of(*names)
      validate { names.each { |name| pixels_within_limit(name) } }
    end
  end

  # nil for a picture within the limit, for one already stored (a blob or its signed id), and where libvips is not
  # installed (nothing is resized there either).
  def self.problem_with(file)
    require "active_storage/vips"
    return unless ActiveStorage::VIPS_AVAILABLE

    image = open_header(file) or return
    :too_many_pixels if image.width * image.height > MAX_PIXELS.fetch(kind_of(image))
  rescue Vips::Error
    :content_type
  end

  # "uhdr" is how newer versions of libvips open a phone's HDR JPEG.
  def self.kind_of(image)
    return :other unless image.get("vips-loader").start_with?("jpeg", "uhdr")

    image.get_fields.include?("interlaced") ? :progressive : :jpeg
  end

  def self.open_header(file)
    file = file[:io] if file.is_a?(Hash)
    return Vips::Image.new_from_buffer(file.string, "") if file.is_a?(StringIO)

    path = file.is_a?(Pathname) ? file.to_s : file.try(:path)
    Vips::Image.new_from_file(path, access: :sequential) if path
  end
  private_class_method :kind_of, :open_header

  private

  def pixels_within_limit(name)
    return if errors.include?(name)

    new_pictures(name).each do |file|
      problem = PictureLimits.problem_with(file)
      return errors.add(name, problem) if problem
    end
  end

  def new_pictures(name)
    change = attachment_changes[name.to_s]
    return change.attachables if change.respond_to?(:attachables)

    change.respond_to?(:attachable) ? [change.attachable] : []
  end
end
