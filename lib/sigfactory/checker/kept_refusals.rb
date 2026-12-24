# frozen_string_literal: true
# rbs_inline: enabled

require_relative "../cache_file"

module Sigfactory
  # What Steep said of a file's refused calls (Project#refused_by_choice),
  # kept from one run to the next: asking takes Steep every signature of the
  # app again, and most runs change none of what it reads. Each checked file
  # has the key its answer was given for, and an answer under another key is
  # none. ScarpProject makes the key, from everything the answer depends on.
  # With no path nothing is kept.
  class KeptRefusals
    # @rbs @path: String?
    # @rbs @entries: Hash[String, untyped]?

    # @rbs path: String?
    #: (String?) -> void
    def initialize(path)
      @path = path
    end

    # The line, column, and id of each refusal another overload explains,
    # or nil when no answer was kept for this key.
    # @rbs file: String
    # @rbs key: String
    #: (String, String) -> Array[[Integer, Integer, String]]?
    def fetch(file, key)
      entry = entries[file]
      return unless entry.is_a?(Hash) && entry["key"] == key

      rows = entry["refusals"]
      return unless rows.is_a?(Array)
      return unless rows.all? { |row| row.is_a?(Array) && row.size == 3 && row[0].is_a?(Integer) && row[1].is_a?(Integer) && row[2].is_a?(String) }

      rows
    end

    # Keeps the answers, each with its key, and forgets the files that are
    # not among the checked ones any more.
    # @rbs answers: Hash[String, [String, Array[[Integer, Integer, String]]]]
    # @rbs checked: Array[String]
    #: (Hash[String, [String, Array[[Integer, Integer, String]]]], Array[String]) -> void
    def keep(answers, checked)
      path = @path
      return if path.nil? || answers.empty?

      given = answers.transform_values { |key, rows| { "key" => key, "refusals" => rows } }
      @entries = entries.slice(*checked).merge(given)
      CacheFile.write(path, @entries)
    end

    # Whether anything is kept.
    #: () -> bool
    def on? = !@path.nil?

    private

    #: () -> Hash[String, untyped]
    def entries
      @entries ||= begin
        path = @path
        read = path && CacheFile.read(path)
        read.is_a?(Hash) ? read : {} #: Hash[String, untyped]
      end
    end
  end
end
