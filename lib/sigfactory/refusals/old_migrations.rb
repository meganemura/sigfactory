# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"
require_relative "../outline"

module Sigfactory
  # The findings in migrations that the app has put behind it. A migration
  # that ran everywhere is never edited, and it may call a model or a method
  # that the app has no more, so what the checker says of it asks for
  # nothing. One that is still to run is code as any other. Only the app
  # knows where the line is, so config/sigfactory.rb names a version
  # (`Sigfactory.check_migrations_after`), and the findings up to it stay
  # out of the list. The caller says how many.
  #
  # The checker reads the old migrations all the same, so no type depends on
  # the version. Pure: paths, texts, and findings in. It knows Prism and
  # nothing of Steep or files.
  module OldMigrations
    # The version, the name, and the scope that Rails takes from the name of a
    # migration's file.
    FILE = /\A(\d+)_([_a-z0-9]*)\.?([_a-z0-9]*)?\.rb\z/ #: Regexp

    # The least version that is a time, as rails generate writes one. A lower
    # one counts the files of its folder: 001, 002.
    TIME = 10**13 #: Integer

    # The version of the migration in the file, or nil for any other file.
    # The block gives the text of a file, or nil. A file is a migration where
    # Rails would run it as one: its class has the name of the file and
    # inherits from ActiveRecord::Migration. The folder alone does not say it:
    # test/db/migrate/ holds the tests of migrations. A base class of the
    # app's own is not followed, so such a migration is checked as other code.
    # @rbs path: String
    #: (String) { (String) -> String? } -> Integer?
    def self.version(path)
      match = FILE.match(File.basename(path)) or return
      text = yield(path) or return
      result = Trees.parse(text)
      return unless result.success?

      # Rails asks the app's inflections for the name, which may keep an
      # acronym in capitals, so the case does not count.
      name = match[2].to_s.delete("_")
      match[1].to_i if result.value.statements.body.any? { |node| node.is_a?(Prism::ClassNode) && node.name.to_s.casecmp?(name) && migration?(node.superclass) }
    end

    # Whether the superclass is ActiveRecord::Migration, or the class of one
    # version of Rails, as ActiveRecord::Migration[8.1].
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.migration?(node)
      node = node.receiver if node.is_a?(Prism::CallNode) && node.name == :[]
      !node.nil? && Outline.written(node)&.delete_prefix("::") == "ActiveRecord::Migration"
    end

    # Whether a migration's version is up to the other one. A count and a time
    # stand in one order only where the folder went from counts to times: a
    # folder that still counts, as the one of a second database, gets its next
    # file with a low number too.
    # @rbs version: Integer
    # @rbs after: Integer
    # @rbs beside: Array[String] -- the names of the files in its folder
    #: (Integer, Integer, Array[String]) -> bool
    def self.old?(version, after, beside)
      return false if version > after

      after < TIME || version >= TIME || beside.any? { |name| FILE.match(name)&.[](1).to_i >= TIME }
    end

    # The findings to show, and those of the migrations up to the version. A
    # file that the caller was asked about by its own name shows what it has.
    # @rbs found: Array[Diagnostic]
    # @rbs after: Integer?
    # @rbs beside: ^(String) -> Array[String] -- the names of the files in the folder of a path
    # @rbs named: Array[String]
    #: (Array[Diagnostic], after: Integer?, beside: ^(String) -> Array[String], ?named: Array[String]) { (String) -> String? } -> [Array[Diagnostic], Array[Diagnostic]]
    def self.apart(found, after:, beside:, named: [], &text)
      return [found, []] unless after

      old = (found.map(&:path).uniq - named).select do |path|
        version = version(path, &text)
        version && old?(version, after, beside.call(path))
      end.to_set
      found.partition { !old.include?(_1.path) }
    end
  end
end
