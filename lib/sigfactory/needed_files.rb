# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  # Which signature files an app needs, where the rounds read more of its Ruby
  # than a check does. The rounds type every test, task, and script for the
  # calls it makes, so each class there, and each class of a library that only
  # such a file names, has a signature while they run. No check reads those
  # files, so a class of theirs is left out of what the rounds leave behind,
  # unless a signature that stays names it, as the type of a parameter that
  # a test gives a double to does.
  #
  # It is pure: the files and the names in, the files that stay out. It reads
  # a signature by the constants its text spells, and never leaves out one
  # whose name some text it is given spells.
  module NeededFiles
    CONSTANT = /[A-Z]\w*(?:::[A-Z]\w*)*/ #: Regexp

    # @rbs files: Hash[String, String] -- each signature file with its text
    # @rbs beside: Hash[String, String] -- the path of each file that may go, by the name of the class it declares
    #: (Hash[String, String], Hash[String, String]) -> Hash[String, String]
    def self.of(files, beside)
      open = beside.values.to_set
      pending = files.keys.reject { open.include?(_1) }
      kept = pending.to_set
      while (path = pending.pop)
        files.fetch(path).scan(CONSTANT) do |found|
          parts = found.to_s.split("::")
          (1..parts.size).each do |size|
            named = beside[parts.take(size).join("::")]
            pending << named if named && files.key?(named) && kept.add?(named)
          end
        end
      end
      files.select { |file, _| kept.include?(file) }
    end
  end
end
