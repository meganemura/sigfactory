# frozen_string_literal: true
# rbs_inline: enabled

require_relative "rake_files"

module Sigfactory
  # The files of the app that a library reads as text and runs on an object
  # of its own, as Puma runs config/puma.rb on its DSL. `threads`, `pin`,
  # and `add` at the top of such a file are calls on that object, and the
  # checker would read them as calls on Object. Which object a file runs on
  # is never written here: Reflect hands the library a file of its own
  # under the same name, and the file says what self is there. A file that
  # no library ran, or that ran on an object with methods of its own, is
  # read as it is, with the reason.
  #
  # It is pure: paths, texts, and what Reflect saw in, the text the checker
  # reads out. It knows nothing of Steep or files.
  module LibraryFiles
    # The files Reflect asks the libraries about: each library's own
    # default place, since any other place is an argument of a command.
    PATHS = %r{\Aconfig/(?:importmap|puma|puma/[^/]+|sitemap)\.rb\z} #: Regexp

    # The paths of these that Reflect asks the libraries about.
    # @rbs paths: Array[String]
    #: (Array[String]) -> Array[String]
    def self.among(paths) = paths.grep(PATHS).sort.uniq

    # The text the checker reads for a file that runs on an object of
    # owner, a class, or nil with the reason it is read as it is.
    # @rbs text: String
    # @rbs owner: String
    #: (String, String) -> [String?, String?]
    def self.wrap(text, owner) = RakeFiles.wrap(text, owner)
  end
end
