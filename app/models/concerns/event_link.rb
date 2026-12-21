# frozen_string_literal: true

# An event's own address (owner, 2026-12-21): /t/<slug> for a tournament, /leagues/<slug> for a league. Made from the
# name when the event is created (Event#populate_slug); the organizer may choose another on the event's form, tidied
# into letters, digits and hyphens. Every address an event had keeps leading to it (EventOldSlug), so a link already
# shared never breaks, and no other event can take it.
module EventLink
  extend ActiveSupport::Concern

  FORMAT = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/
  # A league's page also opens by its record's code (/leagues/<uuid>), so an address never looks like one.
  CODE = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/
  MAX = 80

  # "  SAL League! " gives "sal-league"; "Liga Açores #1" gives "liga-acores-1"; nothing usable gives "".
  def self.tidy(text)
    text.to_s.parameterize.tr("_", "-").squeeze("-").first(MAX).gsub(/\A-+|-+\z/, "")
  end

  included do
    has_many :old_slugs, class_name: "EventOldSlug", dependent: :delete_all

    # Before populate_slug: a typed address is tidied, and one with nothing usable is made again from the name.
    before_validation :tidy_slug, if: -> { will_save_change_to_slug? && slug.present? }
    validate :slug_well_formed, if: -> { will_save_change_to_slug? && slug.present? }
    after_update :keep_old_slug, if: :saved_change_to_slug?
  end

  class_methods do
    # The event at this address, its own or an old one; nil when none.
    def at_link(link)
      link = link.to_s
      return if link.blank?

      find_by(slug: link) || where(id: EventOldSlug.where(slug: link).select(:event_id)).first
    end
  end

  # Whether this address is the event's own one (and not an old one or its code).
  def own_link?(link) = link.to_s == slug

  private

  def tidy_slug
    self.slug = EventLink.tidy(slug)
  end

  def slug_well_formed
    errors.add(:slug, :invalid) if !slug.match?(FORMAT) || slug.match?(CODE)
    errors.add(:slug, :taken) if EventOldSlug.where(slug: slug).where.not(event_id: id).exists?
  end

  # The address it had stays the event's; going back to an old address makes it the own one again.
  def keep_old_slug
    before = slug_before_last_save
    old_slugs.where(slug: slug).delete_all
    old_slugs.find_or_create_by!(slug: before) if before.present?
  end
end
