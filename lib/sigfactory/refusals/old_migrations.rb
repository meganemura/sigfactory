# frozen_string_literal: true
# rbs_inline: enabled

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
  # the version. Pure: paths, texts, and findings in. It knows nothing of
  # Steep or files.
  module OldMigrations
    # A file that Rails takes a version from: digits, and a name after them.
    VERSIONED = %r{(?:\A|/)(\d+)_[^/]*\.rb\z} #: Regexp

    # A folder of migrations by its name, as Rails names one per database:
    # db/migrate, db/queue_migrate.
    FOLDER = %r{(?:\A|/)db/(?:[^/]+/)*\w*migrate/} #: Regexp

    # A migration in any other folder, as a second path of the app's
    # database.yml. The digits alone do not say it: db/seeds/001_users.rb
    # runs again and again.
    MIGRATION = /<\s*(?:::)?ActiveRecord::Migration\b/ #: Regexp

    # The version of the migration at the path, or nil for any other file.
    # The block gives the text of a file, or nil.
    # @rbs path: String
    #: (String) { (String) -> String? } -> Integer?
    def self.version(path)
      digits = path[VERSIONED, 1] or return
      digits.to_i if path.match?(FOLDER) || yield(path)&.match?(MIGRATION)
    end

    # The findings to show, and those of the migrations up to the version. A
    # file that the caller was asked about by its own name shows what it has.
    # @rbs found: Array[Diagnostic]
    # @rbs after: Integer?
    # @rbs named: Array[String]
    #: (Array[Diagnostic], after: Integer?, ?named: Array[String]) { (String) -> String? } -> [Array[Diagnostic], Array[Diagnostic]]
    def self.apart(found, after:, named: [], &text)
      return [found, []] unless after

      old = (found.map(&:path).uniq - named).select { |path| version(path, &text)&.<=(after) }.to_set
      found.partition { !old.include?(_1.path) }
    end
  end
end
