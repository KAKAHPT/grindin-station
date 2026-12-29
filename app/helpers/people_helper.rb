# frozen_string_literal: true

# What the list of names shows of each person (shared by the server's answers and the lists drawn with a page).
module PeopleHelper
  # The picture and the country only of a profile the viewer may open.
  def person_row(user, id: user.id, name: user.name, note: nil, open: ranking_visible?(user))
    { id: id, name: name, line: person_line(user, open), pic: (person_picture(user) if open), note: note }
  end

  # The active organizers, drawn with the page: they are few, and public on the organizers' page.
  def organizer_rows(organizers)
    organizers.preload(user: WhoHelper::AVATAR).sort_by { |organizer| organizer.name.to_s.downcase }.map do |organizer|
      person_row(organizer.user, id: organizer.id, name: organizer.name.to_s.squish, open: true)
    end
  end

  # The options of a select of people (people/_select): what it reads without JavaScript, and the two lines of its row.
  def person_option(id, name, line) = [[line, name].compact.join(" · "), id, { data: { name: name, line: line } }]

  def organizer_option(organizer, id)
    handle = "@#{organizer.user.handle}" if organizer.user.handle
    [[organizer.name, handle].compact.join(" · "), id, { data: { name: organizer.name, line: handle } }]
  end

  # On the Staff: the e-mail the owner typed, or the @handle of somebody picked by name.
  def staff_contact(staff)
    return staff.user.email_address unless staff.by_name?

    "@#{staff.user.handle}" if staff.user.handle
  end

  private

  def person_line(user, open)
    country = country_name(user.country) if open && user.country.present?
    [("@#{user.handle}" if user.handle), country].compact.join(" · ")
  end

  def person_picture(user)
    url_for(user.avatar.variant(:thumb)) if user.avatar.attached?
  end
end
