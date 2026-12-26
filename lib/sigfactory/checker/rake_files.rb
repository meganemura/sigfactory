# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
require_relative "../trees"

module Sigfactory
  # The app's Rake files, as the checker reads them. Rake loads a Rakefile
  # and each `.rake` file with `load`, so its top level runs on Ruby's main
  # object, which Rake's own file extends with Rake's DSL: `task`,
  # `namespace`, and `desc` are calls on self there. The checker reads the
  # top level of a file as an instance of Object, so the text it reads ends
  # with a note that self there is a class written in RBS alone (MAIN),
  # whose signature includes the modules Reflect saw main extended with.
  #
  # The note stands on a line after the last, so every line of the file
  # stays where it is and every column too, whatever the first line holds. A
  # body of a method around the file would give self as well, but Ruby
  # refuses a class or a constant there, and it needs a first line with no
  # code. A text the note cannot follow is read as it is, with the reason:
  # one that does not parse, or data after `__END__`.
  #
  # A project may keep its tasks in a `.rb` file that a Rake file requires. No
  # name says so, but its text does: a call of `task` or `namespace` on
  # Ruby's main, which answers neither until Rake is there (`tasks?`). The
  # caller then asks the checker about that file wrapped too, and `gone`
  # says which refusals that takes back.
  #
  # It is pure: a path or a text in, the text the checker reads out. It
  # knows Prism, and nothing of Steep, files, or Rake's code.
  module RakeFiles
    # The feature Rake's command requires before it loads a Rake file.
    FEATURE = "rake" #: String

    # The calls with no receiver whose block Rake runs where it is
    # written: `namespace` yields to its block in place, so a def there
    # is a def of the top level.
    IN_PLACE = %w[namespace].freeze #: Array[String]

    # The globs that find the Rake files under a root.
    PATTERNS = %w[**/*.rake **/Rakefile].freeze #: Array[String]

    # The class the checker reads a Rake file's top level as.
    MAIN = "Sigfactory::RakeMain" #: String

    # Whether Rake loads the file at path, a path from the root: a `.rake`
    # file or a Rakefile.
    # @rbs path: String
    #: (String) -> bool
    def self.file?(path) = path.end_with?(".rake") || File.basename(path) == "Rakefile"

    # A call of Rake's at the start of a line, in a file of any name.
    DEFINES = /^(?:task|multitask|namespace)[ (]/ #: Regexp

    TASKS = /\AType `::Object` does not have method `(?:task|multitask|namespace)`/ #: Regexp
    ON_MAIN = /\AType `::(?:Object|#{MAIN})` does not have method `([^`]+)`/ #: Regexp

    # Whether the refusals of a file say that it defines tasks.
    # @rbs refused: Array[Diagnostic]
    #: (Array[Diagnostic]) -> bool
    def self.tasks?(refused) = refused.any? { TASKS.match?(_1.message) }

    # The refusals of a file on Ruby's main that the checker takes back once
    # it reads the file as a Rake file. A name Rake does not know stays.
    # @rbs before: Array[Diagnostic]
    # @rbs after: Array[Diagnostic]
    #: (Array[Diagnostic], Array[Diagnostic]) -> Array[Diagnostic]
    def self.gone(before, after)
      left = after.to_set { |row| [row.line, row.message[ON_MAIN, 1]] }
      before.select { |row| (name = row.message[ON_MAIN, 1]) && !left.include?([row.line, name]) }
    end

    # The text the checker reads for a Rake file's text, or nil with the
    # reason it is read as it is. LibraryFiles names another class.
    # @rbs text: String
    # @rbs main: String
    #: (String, ?String) -> [String?, String?]
    def self.wrap(text, main = MAIN)
      result = Trees.parse(text)
      return [nil, "it does not parse"] unless result.success?
      return [nil, "it has data after __END__"] if result.data_loc

      ["#{text}#{"\n" unless text.empty? || text.end_with?("\n")}# @type self: ::#{main}\n", nil]
    end

    # The RBS of MAIN, given the modules main is extended with.
    # @rbs extends: Array[String]
    #: (Array[String]) -> String
    def self.signature(extends)
      mixins = extends.map { "    include ::#{_1}\n" }.join
      namespace, name = MAIN.split("::")
      "module #{namespace}\n  class #{name}\n#{mixins}  end\nend\n"
    end
  end
end
