# frozen_string_literal: true
# rbs_inline: enabled

require "digest"
require "prism"
require_relative "cache_file"

module Sigfactory
  # What a boot worked out from the texts of the libraries alone, kept under
  # .sigfactory/cache/ for the next boot: an app's own files change between
  # two boots, and its libraries rarely do.
  #
  # Each value is kept under a digest of all it is made from: the source of
  # the reader that made it, Ruby, Prism, and what the caller names. So a
  # caller names every input, the texts themselves among them and never a
  # path or a time in place of one, and keeps nothing that it asked the
  # process. It knows nothing of what the values mean.
  class LibraryCache
    # @rbs @path: String?
    # @rbs @held: Hash[String, untyped]

    # A cache with no path keeps its values for the process alone.
    # @rbs path: String?
    #: (?String?) -> void
    def initialize(path = nil)
      @path = path
      read = path && CacheFile.read(path)
      @held = read.is_a?(Hash) ? read : {}
    end

    # A digest that starts with what every value depends on: reader is the
    # file whose code makes it.
    # @rbs reader: String
    #: (String) -> Digest::SHA256
    def self.key(reader)
      key = Digest::SHA256.new
      [File.binread(reader), RUBY_DESCRIPTION, Prism::VERSION].each { add(key, _1) }
      key
    end

    # Adds a text with its length, so two lists of texts never give one key.
    # @rbs key: Digest::SHA256
    # @rbs text: String
    #: (Digest::SHA256, String) -> void
    def self.add(key, text)
      key << text.bytesize.to_s << ":" << text
    end

    # The value of the name kept under the key, or nil. A file holds the last
    # value of each name alone.
    # @rbs name: String
    # @rbs key: String
    #: (String, String) -> untyped
    def read(name, key)
      row = @held[name]
      row["value"] if row.is_a?(Hash) && row["key"] == key
    end

    # @rbs name: String
    # @rbs key: String
    # @rbs value: untyped
    #: (String, String, untyped) -> void
    def write(name, key, value)
      @held[name] = { "key" => key, "value" => value }
      (path = @path) && CacheFile.write(path, @held)
    end
  end
end
