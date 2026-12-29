# frozen_string_literal: true

module People
  # The accounts whose name or handle has the letters typed so far, LIMIT at most: those that start with them first,
  # then those with a word that does. When nobody has them, whoever is one letter away (wrong, missing, extra or
  # swapped).
  class Search
    LIMIT = 6
    MIN_LENGTH = 2
    # A short text is one letter away from too many names.
    MIN_LENGTH_ALIKE = 4
    LONG = 8 # from here on two letters may be wrong
    MAX_LENGTH = 100
    CANDIDATES = 200
    STARTS_WITH = "CASE WHEN users.search_text LIKE ? THEN 0 WHEN users.search_text LIKE ? THEN 1 ELSE 2 END"

    # As users.search_text has it (the database makes that column: see the migration).
    def self.plain(text)
      letters = text.to_s.scrub("").delete("\0").downcase.unicode_normalize(:nfd).gsub(/[\u0300-\u036f]/, "")
      letters.tr("øłđðħı", "olddhi").squish
    end

    # How many letters apart the text and the start of the name are; two swapped neighbours count once.
    def self.distance(text, name) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/MethodLength -- one table, filled once
      before = nil
      row = (0..name.length).to_a
      text.each_char.with_index(1) do |letter, i|
        line = [i]
        name.each_char.with_index(1) do |other, j|
          cost = letter == other ? 0 : 1
          line << [row[j] + 1, line[j - 1] + 1, row[j - 1] + cost].min
          swapped = i > 1 && j > 1 && letter == name[j - 2] && text[i - 2] == other
          line[j] = [line[j], before[j - 2] + 1].min if swapped
        end
        before = row
        row = line
      end
      row.min
    end

    def self.call(...) = new(...).call

    def initialize(users, text)
      @users = users
      @text = self.class.plain(text.to_s.first(MAX_LENGTH)).delete_prefix("@").strip
    end

    def call
      return [] if @text.length < MIN_LENGTH || !@text.match?(/[[:alnum:]]/)

      with_the_letters.presence || alike
    end

    private

    def with_the_letters
      scope = @text.split.reduce(@users) { |users, word| users.where("users.search_text LIKE ?", "%#{like(word)}%") }
      first = User.sanitize_sql_array([STARTS_WITH, "#{like(@text)}%", "% #{like(@text)}%"])
      scope.order(Arel.sql(first), :name, :id).limit(LIMIT).to_a
    end

    def alike
      return [] if @text.length < MIN_LENGTH_ALIKE
      return one_letter_away if @text.length < LONG

      near = candidates.map { |id, name| [letters_away(name), name, id] }.select { |away,| away <= 2 }
      ids = near.sort.first(LIMIT).map(&:last)
      @users.where(id: ids).in_order_of(:id, ids).to_a
    end

    # A short text has few groups of letters to share (jhon and john only one): every way of being one letter away is
    # asked for, from the start of a word.
    def one_letter_away
      pattern = "\\m(#{slips.uniq.map { |letters| letters.map { |one| regexp(one) }.join }.join('|')})"
      @users.where("users.search_text ~ ?", pattern).order(:name, :id).limit(LIMIT).to_a
    end

    # Any: whatever letter. One wrong, one missing, one too many, two swapped.
    def slips
      letters = @text.chars
      letters.each_index.flat_map do |at|
        before = letters.first(at)
        one = letters[at]
        after = letters.drop(at + 1)
        swapped = [*before, after.first, one, *after.drop(1)] if after.any?
        [[*before, :any, *after], [*before, :any, one, *after], [*before, *after], swapped].compact
      end
    end

    def regexp(letter)
      return "." if letter == :any

      letter.match?(/[[:alnum:]\s]/) ? letter : "\\#{letter}"
    end

    # The index gives the names that share groups of letters with the text; the letters are then counted here.
    def candidates
      User.transaction do
        User.connection.execute("SET LOCAL pg_trgm.word_similarity_threshold = 0.3")
        @users.where("? <% users.search_text", @text)
          .order(Arel.sql(User.sanitize_sql_array(["? <<-> users.search_text", @text])), :id).limit(CANDIDATES)
          .pluck(:id, :search_text)
      end
    end

    # From the start of any word of the name.
    def letters_away(name)
      starts = [0] + name.each_char.with_index.filter_map { |letter, at| at + 1 if letter == " " }
      starts.map { |at| self.class.distance(@text, name[at, @text.length + 2]) }.min
    end

    def like(text) = User.sanitize_sql_like(text)
  end
end
