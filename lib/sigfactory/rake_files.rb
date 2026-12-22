# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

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

    # The text the checker reads for a Rake file's text, or nil with the
    # reason it is read as it is. LibraryFiles names another class.
    # @rbs text: String
    # @rbs main: String
    #: (String, ?String) -> [String?, String?]
    def self.wrap(text, main = MAIN)
      result = Prism.parse(text)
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
