# frozen_string_literal: true

module Organizer
  # Organizer profile, one page per subject (?section=): the organizer's public card (name, logo, banner, description,
  # location, links) shown on /o/:handle, the organizers list and "organized by", each blank one the person's own, and
  # whether the organizer shows in the organizers list (`listed`, on unless they switch it off).
  class AboutController < OrganizerController
    require_organizer
    layout "application"

    SECTIONS = %w[profile links visibility].freeze
    helper_method :about_section, :about_section_param

    def edit
      @organizer = current_organizer
    end

    def update
      # Both images loaded at once: replacing one reads the one stored.
      @organizer = EventOrganizer.with_attached_logo.with_attached_banner.find(current_organizer.id)
      @organizer.assign_attributes(about_params)

      if save_about
        redirect_to edit_organizer_about_path(section: about_section_param), notice: t("organizer.about.saved")
      else
        render :edit, status: :unprocessable_content
      end
    end

    private

    def about_section = SECTIONS.find { |section| section == params[:section] } || SECTIONS.first

    # The first page's address has no section in it.
    def about_section_param = (about_section unless about_section == SECTIONS.first)

    # Active Storage reads each new image back once it is attached: a new logo and a new banner are two reads, the
    # work of the upload, not an N+1.
    def save_about
      Prosopite.pause
      @organizer.save
    ensure
      Prosopite.resume
    end

    # A file left empty keeps the logo or banner already there.
    def about_params
      attributes = params.expect(event_organizer: [:name, :description, :location, :logo, :banner, :listed,
                                                   { links: EventOrganizer::LINKS }])
      attributes.delete(:logo) if attributes[:logo].blank?
      attributes.delete(:banner) if attributes[:banner].blank?
      attributes
    end
  end
end
