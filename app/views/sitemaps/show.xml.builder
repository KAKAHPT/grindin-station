# frozen_string_literal: true

xml.instruct! :xml, version: "1.0", encoding: "UTF-8"
xml.urlset xmlns: "http://www.sitemaps.org/schemas/sitemap/0.9" do
  @pages.each { |url| xml.url { xml.loc url } }
  @events.each do |event|
    xml.url do
      xml.loc event.is_a?(League) ? league_url(event.slug) : play_event_url(event.slug)
      xml.lastmod event.updated_at.to_date.iso8601
    end
  end
  @circuits.each do |circuit|
    xml.url do
      xml.loc circuit_url(circuit)
      xml.lastmod circuit.updated_at.to_date.iso8601
    end
  end
  @organizers.each { |handle| xml.url { xml.loc organizer_profile_url(handle) } }
  euro_articles.each { |article| xml.url { xml.loc euro_article_url(article.slug) } }
  @profiles.each do |user|
    xml.url do
      xml.loc profile_url(user.handle)
      xml.lastmod user.updated_at.to_date.iso8601
    end
  end
  @teams.each do |team|
    xml.url do
      xml.loc team_url(team)
      xml.lastmod team.updated_at.to_date.iso8601
    end
  end
end
