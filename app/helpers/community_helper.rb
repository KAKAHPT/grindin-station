# frozen_string_literal: true

# Organizer mode → Community (organizer/community): its head, tabs, rows and column heads.
module CommunityHelper
  # Names said in full before "and N more".
  COMMUNITY_NAMES = 3
  # The Metagame tab's rows before See all, and the countries before "N more".
  COMMUNITY_COMMANDERS = 8
  COMMUNITY_COUNTRIES = 6

  # "184 players from 11 countries have played your tournaments."
  def community_line(head)
    who = [t("community.head.players", count: head.players)]
    who << t("community.head.from", count: head.countries) if head.countries.positive?
    t("community.head.line", count: head.players, who: who.join(" "))
  end

  # [[figure, its words]], without the average while nobody is rated.
  def community_figures(head)
    figures = [[head.came_back, t("community.head.came_back", count: head.came_back)],
               [head.recent, t("community.head.recent", count: head.recent)]]
    figures << [head.average_elo, t("community.head.average_elo")] if head.average_elo
    figures
  end

  # How many each tab holds; nothing for the two that are not lists.
  def community_tab_count(community, tab)
    case tab
    when "players" then community.members.size
    when "champions" then community.champions.size
    when "euro" then community.euro_tickets.size
    end
  end

  # Whole, for a share between 0 and 1.
  def community_share(share) = percent((share * 100).round)

  # A commander's games won out of those played, a dash without one.
  def community_win_rate(row)
    games = row.wins + row.losses + row.draws
    games.positive? ? community_share(row.wins.fdiv(games)) : t("community.nothing")
  end

  # The picture of a profile the organizer can open (user), else the initials.
  def community_face(name, user = nil)
    if user&.avatar&.attached?
      return image_tag(url_for(user.avatar.variant(:thumb)), alt: "", width: 32, height: 32, class: "sx-pic",
                                                             loading: "lazy")
    end

    tag.span(class: "sx-pic sx-ini", aria: { hidden: true },
             data: { who_initial: name.to_s.split.first(2).pluck(0).join.upcase })
  end

  # "🇵🇹 Portugal", or a dash for a profile that does not say or cannot be opened.
  def community_from(code)
    return t("community.nothing") if code.blank?

    safe_join([tag.span(country_flag(code), class: "cm-flag", aria: { hidden: true }), country_name(code)], " ")
  end

  # "Portugal · Elo 1648", what of the two there is (a phone's second line, where a long country is cut, never the Elo).
  def community_facts(member)
    facts = [(tag.span(community_from(member.country), class: "cm-cut") if member.country),
             (tag.span(t("community.elo", elo: member.elo)) if member.elo)].compact
    facts.any? ? safe_join(facts, tag.span(" · ")) : t("community.nothing")
  end

  # "1st of 48", nil without a place.
  def community_place(member)
    return if member.position.nil?

    t("community.place", ordinal: member.position.ordinalize, position: member.position, total: member.field)
  end

  # A column's head: a click orders by it, a second one turns it round. From the page's own address and parameters only
  # (url_for would read ?host= as another site's); it starts from the first page.
  def community_sort_head(list, column, number: false)
    sorted = { "asc" => "ascending", "desc" => "descending" }.fetch(list.dir) if list.sort == column
    tag.th(scope: "col", class: ("odt-num" if number), data: { sort: column, col: column },
           aria: { sort: sorted || "none" }) do
      link_to(t("community.columns.#{column}"), community_sort_path(list, column), data: { standings_sort: column })
    end
  end

  def community_sort_path(list, column)
    dir = Organizers::Community::Order::SORTS.fetch(column)
    dir = (%w[asc desc] - [list.dir]).first if list.sort == column
    query = { **list.filters, sort: column, dir: dir, locale: params[:locale].presence }
    "#{request.path}?#{query.compact.to_query}"
  end

  # The choices of one of the Players tab's lists ([[words, value]]), everyone first.
  def community_choices(list, field)
    choices =
      case field
      when :country
        list.countries.map { |code, players| ["#{country_flag(code)} #{country_name(code)} (#{players})", code] }
      when :regularity
        Organizers::Community::REGULARITIES.map { |group| [t("community.regularity.#{group}"), group] }
      when :seen
        Organizers::Community::List::SEEN.keys.map { |span| [t("community.filters.seen_in.s#{span}"), span] }
      end
    [[t("community.filters.any_#{field}"), ""]] + choices
  end

  # The day where the event is, or that it has none yet, and whether one needs an invitation.
  def community_event_line(event)
    [event_date(event, "%-d %b %Y"), (t("community.menu.by_invitation") if event.invitation_only)].compact.join(" · ")
  end

  # "Rita, Marek, Ines and 2 more".
  def community_names(users)
    names = users.first(COMMUNITY_NAMES).map(&:name)
    more = users.size - names.size
    names << t("community.invite.more", count: more) if more.positive?
    names.to_sentence
  end

  # Why an invitation or a message was not sent. kind: :invitations or :messages, whose limits of a day differ.
  def community_refusal(refused, kind)
    return t("community.refused.#{refused.reason}", count: refused.count) unless refused.reason == :day_limit
    return t("community.refused.messages_limit") if kind == :messages

    t("community.refused.invitations_left", count: refused.count)
  end

  # Who chose a Euro ticket's holder, or how long is left to; nil when there is neither.
  def community_chosen(ticket)
    case ticket.chosen_by
    when :you then t("community.euro.you")
    when :person then ticket.chooser
    when :grindin then t("community.euro.grindin")
    else t("community.euro.days_left", count: ticket.days_left) if ticket.days_left
    end
  end

  # [[group, count]] of a strip, without those that are empty.
  def community_parts(counts) = counts.select { |_group, count| count.positive? }.to_a
end
