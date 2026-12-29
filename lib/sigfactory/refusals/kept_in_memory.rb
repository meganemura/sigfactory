# frozen_string_literal: true
# rbs_inline: enabled

require_relative "../results"
require_relative "../signatures"

module Sigfactory
  # An association may give a record with no row, or nil, where a text of the
  # app writes it in memory (PendingAssociations, KeptRecords), and its type
  # says so at every read. Most reads are of a record that a query loaded, so
  # a check that refused each of them would refuse right code. So the check
  # reads the signatures with the types that a loaded record has.
  #
  # The same holds for an enum on a column with no nil (Signatures.named_values):
  # its reader gives nil only for a stored value past the enum, and code that
  # calls a method on the value is right.
  #
  # Pure: texts in, texts out. It knows nothing of the checker or files.
  module KeptInMemory
    # What the check takes for granted of such an association.
    PREMISE = "the check reads it as a query loaded it; code of the app may also put a record with no row, or nil, there in memory, as its written type says" #: String

    # What the check takes for granted of an enum on a column with no nil.
    ENUM_PREMISE = "the check reads it as one of the values that the enum names; it is nil where the row holds another one, as its written type says" #: String

    # Where Signatures writes a model's readers beside the model itself: on
    # the interface that a module of the app takes as self, and in the modules
    # that a def of the model reaches with super.
    READERS = /::(?:_Record|Generated(?:Attribute|Association)Methods)\z/ #: Regexp

    # A signature file as the check reads it, or nil where it says the same.
    # An association that the database holds to its row has a value on every
    # loaded record and may lack one before the row is written, so the
    # interface of an unsaved record says the nil that its reader no longer has.
    # @rbs text: String
    # @rbs held: Hash[String, String] -- what a loaded record gives, by the member (`LineItem#order`)
    #: (String, Hash[String, String]) -> String?
    def self.loaded(text, held)
      owner = nil #: String?
      filled = [] #: Array[String]
      replaced = false #: bool
      read = text.lines.map do |line|
        if (opened = line[/\A(?:class|module|interface) (?:::)?([\w:]+)/, 1])
          owner = opened.sub(READERS, "")
          replaced = opened.end_with?("Methods")
          next line unless opened.end_with?("::_Unsaved")

          body = text[/^#{Regexp.escape(line)}.*?^end$/m].to_s
          said = filled.reject { |reader| body.include?(" #{reader[/\Adef \w+:/]}") }.map { |reader| "  #{Signatures.pure(reader)}\n" }
          filled = []
          next [line, *said].join
        end
        line = line.gsub(Signatures::KEPT_PROXY, Signatures::PROXY_NAME)
        name = line[/\A\s*(?:%a\{pure\} )?def (\w+[?!]?): \(\) -> /, 1] or next line
        type = held["#{owner}##{name}"] or next line
        given = line.sub(/ -> .*$/) { " -> #{type}" }
        # A list of keys is never nil, and a def of the model's own that
        # reaches the reader with super may give anything.
        filled |= ["def #{name}: () -> #{type}?"] if given != line && type.match?(/\A(?:[\w:]+|\(.*\))\z/) && !replaced
        given
      end.join
      read unless read == text
    end

    # Whether the checker refuses a value only since the type that sigfactory
    # wrote for its place also says what the association may hold in memory,
    # as `Array[LineItem]` for `Array[LineItem & LineItem::_Unsaved]`: a list
    # takes no list of a narrower type, though the value is right there. A
    # result that a body gives is written with the nil beside it too, as
    # `(LineItem & LineItem::_Unsaved)?`, and takes each of its members.
    # @rbs message: String
    #: (String) -> bool
    def self.wider?(message)
      given, expected = message.scan(/`([^`]*)`/).flatten
      return false unless given && expected

      loaded = expected.gsub(/\((::[\w:]+) & \1::_Unsaved\)/, '\1').gsub(Signatures::KEPT_PROXY, Signatures::PROXY_NAME)
      loaded != expected && (Results.arms(given) - Results.arms(loaded)).empty?
    end
  end
end
