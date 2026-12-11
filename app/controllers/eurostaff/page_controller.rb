# frozen_string_literal: true

module Eurostaff
  # /eurostaff/page: what the championship's public page shows (the Final, its texts, schedule and pictures). For
  # whoever may edit the page; the seats only for whoever may change them.
  class PageController < BaseController
    TEXTS = %i[name season city country venue address latitude longitude starts_on ends_on how_to_qualify about
               discord_url].freeze

    before_action :require_editor
    helper_method :saved_photos

    def edit; end

    def update
      answers = params.expect(championship: [*TEXTS, :seats, :logo, :banner, { photos: [], remove_photo_ids: [],
                                                                               schedule: [%i[day title lines]] }])
      assign(answers)
      changed = championship.changed + championship.attachment_changes.keys
      return render :edit, status: :unprocessable_content unless save

      Audit.record("euro_page_changed", subject: championship, changed: changed)
      redirect_to eurostaff_page_path, notice: t("eurostaff.page.saved")
    end

    private

    # The photos already stored (never the ones of a save that was just refused), each with its file.
    def saved_photos
      @saved_photos ||= ActiveStorage::Attachment.where(record: championship, name: "photos").includes(:blob).to_a
    end

    # Storing several pictures at once reads each attachment with the same query, which is not an N+1.
    # Saved under the championship's lock, so the seats are checked against the pools as they stand then.
    def save
      Prosopite.pause do
        Euro::Championship.transaction do
          Euro::Championship.lock.find(championship.id)
          championship.save
        end
      end
    end

    def require_editor = (not_found unless access.can?(:edit_page))

    def assign(answers)
      championship.assign_attributes(texts(answers).merge(pictures(answers)))
      assign_details(answers)
      assign_photos(Array(answers[:photos]).select { |file| upload?(file) }, Array(answers[:remove_photo_ids]))
    end

    def assign_details(answers)
      championship.schedule = answers[:schedule].map(&:to_h) if answers.key?(:schedule)
      championship.seats = answers[:seats] if answers.key?(:seats) && access.can?(:change_seats)
    end

    # A file field sent empty keeps the picture; only a real upload is ever attached (never a text naming a file).
    def pictures(answers) = answers.slice(:logo, :banner).to_h.select { |_, file| upload?(file) }

    def upload?(value) = value.is_a?(ActionDispatch::Http::UploadedFile)

    # A text sent empty is cleared.
    def texts(answers) = answers.slice(*TEXTS).to_h.transform_values { |text| text.to_s.strip.presence }

    # New photos join the ones kept; the ticked ones leave when the page is saved.
    def assign_photos(added, removed)
      return if added.empty? && removed.empty?

      kept = saved_photos.reject { |photo| removed.include?(photo.id) }.map(&:blob)
      championship.photos = kept + added
    end
  end
end
