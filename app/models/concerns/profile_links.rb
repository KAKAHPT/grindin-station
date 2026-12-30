# frozen_string_literal: true

# Where else a player is (users.links): their page on Moxfield, X, YouTube and Instagram, shown on the public profile.
# A name or a pasted link is kept as the address of that page, without what comes after it. Anything else stays as it
# was typed and is refused, so a link under a network's name never leads anywhere else.
module ProfileLinks
  extend ActiveSupport::Concern

  # icon: the sprite's (app/assets/images/icons.svg). page + prefix + a name = the address; path: what a pasted link
  # keeps.
  Network = Data.define(:label, :icon, :hosts, :page, :prefix, :name, :path)
  NETWORKS = {
    "moxfield" => Network.new(label: "Moxfield", icon: "cards", hosts: ["moxfield.com"], page: "https://moxfield.com/",
                              prefix: "users/", name: /\A[\w.-]{1,60}\z/, path: %r{\A(users/[\w.-]{1,60})(/.*)?\z}),
    "x" => Network.new(label: "X", icon: "x-logo", hosts: ["x.com", "twitter.com"], page: "https://x.com/", prefix: "",
                       name: /\A\w{1,15}\z/, path: /\A(\w{1,15})\z/),
    "youtube" => Network.new(label: "YouTube", icon: "youtube", hosts: ["youtube.com"], page: "https://www.youtube.com/",
                             prefix: "@", name: /\A[\p{L}\p{M}\p{N}_.·-]{1,60}\z/,
                             path: %r{\A((?:@|channel/|c/|user/)[\p{L}\p{M}\p{N}_.·%-]{1,180})(/.*)?\z}),
    "instagram" => Network.new(label: "Instagram", icon: "instagram", hosts: ["instagram.com"],
                               page: "https://www.instagram.com/", prefix: "", name: /\A[\w.]{1,30}\z/,
                               path: /\A([\w.]{1,30})\z/)
  }.freeze

  # The networks' own pages, which are nobody's profile.
  OWN_PAGES = {
    "x" => %w[about compose explore hashtag home i intent login logout messages notifications privacy search settings
              share signup tos],
    "instagram" => %w[about accounts direct explore login logout privacy reel reels search settings share signup
                      stories]
  }.freeze

  included do
    normalizes :links, with: lambda { |links|
      links.to_h.slice(*NETWORKS.keys).to_h { |key, text| [key, ProfileLinks.address(key, text)] }.compact_blank
    }
    validate :links_lead_to_a_profile, if: :will_save_change_to_links?
  end

  def self.address(key, text)
    text = text.to_s.strip
    network = NETWORKS.fetch(key)
    kept = network.path.match(path_of(network, text).to_s)&.[](1) || prefixed(network, text.delete_prefix("@"))
    kept ? network.page + escape(kept) : text
  end

  # An address as this module writes it.
  def self.profile?(key, address)
    network = NETWORKS.fetch(key)
    kept = address.delete_prefix(network.page)
    kept != address && network.path.match(kept)&.[](1) == kept && !kept.match?(%r{(\A|/)@?\.+\z}) &&
      OWN_PAGES.fetch(key, []).exclude?(kept.downcase)
  end

  # What follows the network's own address in a pasted link, without the query; nil when it is not one.
  def self.path_of(network, text)
    hosts = Regexp.union(network.hosts).source
    text[%r{\A(?:https?://)?(?:(?:www|m|mobile)\.)?(?:#{hosts})/([^?#\s]*)(?:[?#]\S*)?\z}i, 1]&.delete_suffix("/")
  end

  # A network's address alone ("x.com") is no name.
  def self.prefixed(network, name)
    site = name.downcase.sub(/\A(?:www|m|mobile)\./, "")
    network.prefix + name if network.name.match?(name) && NETWORKS.values.flat_map(&:hosts).exclude?(site)
  end

  # Letters outside ASCII as an address writes them; what is escaped already stays.
  def self.escape(path) = path.gsub(/[^\x00-\x7F]/) { |letter| ERB::Util.url_encode(letter) }
  private_class_method :path_of, :prefixed, :escape

  # [[key, address]] of the links there are, always in the same order.
  def link_list = NETWORKS.keys.filter_map { |key| [key, links[key]] if links[key].present? }

  private

  def links_lead_to_a_profile
    links.each do |key, address|
      next if ProfileLinks.profile?(key, address)

      errors.add(:base, :link_not_a_profile, label: NETWORKS.fetch(key).label)
    end
  end
end
