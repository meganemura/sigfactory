# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  # A diagnostic's message as two runs over the same code both give it.
  # Between two runs the checker can print one type in two ways: the members
  # of a union or an intersection in another order, and a fresh type
  # variable with another number, since the counter moves with all the code
  # checked before. The shape reads neither, so what a person decided about
  # a message (the shelf, a grading) still holds when only those moved.
  # Pure: a text in, a text out. It knows how the checker prints a type and
  # nothing of what the message says.
  module MessageShape
    OPENING = { "(" => ")", "[" => "]", "{" => "}" }.freeze #: Hash[String, String]

    # It numbers the fresh variables of the whole message by where they
    # first stand, sorts the members of each type, and does both again,
    # since sorting can move the first.
    # @rbs message: String
    #: (String) -> String
    def self.of(message)
      2.times { message = fresh(message).gsub(/`([^`]*)`/) { "`#{sorted($1.to_s)}`" } }
      message
    end

    # @rbs text: String
    #: (String) -> String
    def self.fresh(text)
      numbers = {} #: Hash[String, Integer]
      text.gsub(/\b([A-Z]\w*)\((\d+)\)/) { "#{$1}(#{numbers[$2.to_s] ||= numbers.size + 1})" }
    end

    # The text with the members of each union and intersection sorted, in
    # every group and at the top. Text whose brackets do not close is kept
    # as it is.
    # @rbs text: String
    #: (String) -> String
    def self.sorted(text)
      out = +""
      at = 0
      while at < text.size
        char = text[at].to_s
        unless OPENING.key?(char)
          out << char
          at += 1
          next
        end
        close = closing(text, at)
        return text unless close

        out << char << members(sorted(text[at + 1...close].to_s)) << text[close].to_s
        at = close + 1
      end
      members(out)
    end

    # Where the bracket at the place closes.
    # @rbs text: String
    # @rbs from: Integer
    #: (String, Integer) -> Integer?
    def self.closing(text, from)
      stack = [] #: Array[String]
      (from...text.size).each do |at|
        char = text[at].to_s
        if OPENING.key?(char)
          stack << OPENING.fetch(char)
        elsif OPENING.value?(char)
          return nil unless stack.pop == char
          return at if stack.empty?
        end
      end
      nil
    end

    # A group's members in order, when the group is one union or one
    # intersection. A list (parameters, type arguments) is not reordered.
    # @rbs text: String
    #: (String) -> String
    def self.members(text)
      return text unless split(text, ", ").size == 1

      [" | ", " & "].each do |sign|
        parts = split(text, sign)
        return parts.sort.join(sign) if parts.size > 1
      end
      text
    end

    # The parts of text between each sign that is outside every bracket.
    # @rbs text: String
    # @rbs sign: String
    #: (String, String) -> Array[String]
    def self.split(text, sign)
      parts = [+""]
      depth = 0
      at = 0
      while at < text.size
        char = text[at].to_s
        depth += 1 if OPENING.key?(char)
        depth -= 1 if OPENING.value?(char)
        if depth.zero? && text[at, sign.size] == sign
          parts << +""
          at += sign.size
          next
        end
        parts.fetch(-1) << char
        at += 1
      end
      parts
    end
  end
end
