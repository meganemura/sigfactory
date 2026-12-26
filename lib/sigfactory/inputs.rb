# frozen_string_literal: true
# rbs_inline: enabled

require "digest"

module Sigfactory
  # The files whose change can change what sigfactory writes, each with its
  # digest, read from the app root by the glob patterns they were read with.
  # Reflect requires this file inside the app process, so it loads nothing but
  # Digest.
  Inputs = Data.define(
    :digest, #: String
    :patterns, #: Array[String]
    :files, #: Hash[String, String]
    # The app's other Ruby files, which may name what a render hands a
    # template (HandedLocals). They are kept apart, because the app loads
    # none of them by itself and only the names in them count. Nil where the
    # checker reads no template.
    :rendering #: Hash[String, String]?
  )

  class Inputs
    # The schema, the type declarations, the gems, the files the boot runs,
    # and the routes. Reflect adds a pattern for each directory the app
    # autoloads from, so every file a class or a method can come from is one,
    # and the path of each other file of the app that the boot required.
    # Rails loads an initializer with `load`, so no list of required files
    # names it, and a new one runs on the next boot with no other file
    # changed: the initializers and the environments need a pattern.
    FACTS = [
      "Gemfile.lock",
      "db/schema.rb", "db/*_schema.rb", "db/structure.sql", "db/*_structure.sql",
      "config/sigfactory.rb", "config/application.rb",
      "config/boot.rb", "config/environment.rb", "config/environments/*.rb", "config/initializers/**/*.rb",
      "config/routes.rb", "config/routes/**/*.rb"
    ].freeze #: Array[String]

    QUERY_HELPER = "test/test_helper.rb" #: String

    # The runner never executes tests. Only rely on the boot's load path
    # when every test starts by loading the helper, with no intervening
    # code. System tests may go through the usual base class.
    #: (String) -> bool
    def self.direct_test_loads?(root)
      return false unless File.file?(File.join(root, QUERY_HELPER))

      # The runner can put any project directory first with -I, even
      # before test/. Require unique entry points all the way from the
      # system test base through test_helper to the Rails features.
      base = "test/application_system_test_case.rb"
      features = "**/{application_system_test_case,test_helper,rails/test_help,active_record/testing/query_assertions,active_support/test_case}.{rb,so,bundle}"
      candidates = Dir.glob(features, File::FNM_DOTMATCH, base: root)
      return false unless (candidates - [QUERY_HELPER, base]).empty?

      direct = [%q[require "test_helper"], %q[require 'test_helper']]
      system = [%q[require "application_system_test_case"], %q[require 'application_system_test_case']]
      first = lambda do |source|
        source.each_line.lazy.map(&:strip).find { !_1.empty? && !_1.start_with?("#") }.to_s
      end #: ^(String) -> String
      through = File.file?(File.join(root, base)) && direct.include?(first.call(text(File.join(root, base))))
      # A helper can load code anywhere in the project, including
      # through another support file. Check all Ruby sources for later
      # changes, without requiring them or trusting the load order.
      Dir.glob("**/*.{rb,rake}", File::FNM_DOTMATCH, base: root).all? do |path|
        file = File.join(root, path)
        next false unless File.file?(file)

        source = text(file)
        next false unless query_methods_intact?(source)
        next true if path == QUERY_HELPER || !path.start_with?("test/", "spec/")
        next true unless path.end_with?("_test.rb") || source.match?(%r{\b(?:test_helper|rails/test_help|application_system_test_case)\b})

        line = first.call(source)
        direct.include?(line) || (through && system.include?(line))
      end
    end

    # A query assertion name is evidence of a call only in an ordinary
    # call position. A symbol, an alias, a def or an argument to a
    # visibility macro may instead replace or hide the method. Even a
    # computed removal can revoke the method without spelling its name.
    #: (String) -> bool
    def self.query_methods_intact?(source)
      return false unless source.valid_encoding?
      return false if source.match?(/\b(?:undef(?!:)|undef_method|remove_const)\b/)
      return false if source.match?(/\bremove_method\b(?!\(\s*:(?!assert_)\w+[!?=]?\s*\))/)
      return false if source.match?(/\bQueryAssertions\s*[.=]/)
      return true unless source.match?(/\bassert_(?:no_)?queries\w*\b/)

      calls = /(?:^|[;={])[ \t]*assert_(?:no_)?queries\w*\b(?=[ \t]*(?:\(|\{|do\b))/
      !source.gsub(calls, "").match?(/\bassert_(?:no_)?queries\w*\b/)
    end

    # The files the facts of a project with no Rails app depend on: its
    # gemspec, its lock, which says which libraries its bundle holds, and
    # the switches of config/sigfactory.rb. Its classes and modules are
    # read from the checked files on every run, as the outlines are, so
    # none of its code is an input of the facts.
    PLAIN = ["*.gemspec", "Gemfile.lock", "config/sigfactory.rb"].freeze #: Array[String]

    # What the signatures read besides the facts: the app's own signature
    # files, and what decides which library signatures Steep loads. A change
    # to one of these changes what sigfactory writes, but not what Reflect
    # reads, so it never needs a boot.
    APP_SIGNATURES = "sig/**/*.rbs" #: String
    SIGNATURES = [APP_SIGNATURES, "Steepfile", "rbs_collection.lock.yaml"].freeze #: Array[String]

    # Folders at the top that hold no code that renders a page.
    ASIDE = %w[test spec features db vendor node_modules tmp log public storage coverage].freeze #: Array[String]

    # The Ruby a process runs on, as far as it decides what the facts say:
    # with no signature of a library to go by, the facts hold what Ruby's
    # own classes define where a gem adds to them, and a new minor Ruby
    # adds and removes such classes and methods. A patch release is left
    # out: the machines of a team and their CI often differ by one, and
    # committed facts that failed there would be read again for nothing.
    RUBY = RUBY_VERSION[/\A\d+\.\d+/].to_s #: String

    # A pattern that begins so names files of a library that no lock pins,
    # from the app's root: a gem of a path, or a file that is in no gem.
    LIBRARY = "." #: String

    # sigfactory's own output is never an input.
    OUTPUT = "sig/sigfactory/" #: String

    # The comment, on one of the first two lines, that names the encoding of
    # a Ruby file.
    ENCODING = /\A(?:#!.*\n)?[ \t]*#.*?coding[ \t]*[:=][ \t]*\K[\w.-]+/n #: Regexp

    # The text of a file, in UTF-8. Ruby runs a file with other bytes in a
    # comment, or behind __END__, and one that names another encoding, while
    # a match against such a text raises, so one byte would end the whole
    # run. A byte that stands for no character is written as U+FFFD, and
    # each line stays where it is. A text in an encoding it names is
    # written in UTF-8, name and all: there the second byte of a character
    # can be a backslash, which would hide the end of a string.
    # @rbs path: String
    #: (String) -> String
    def self.text(path)
      text = File.read(path, encoding: "UTF-8")
      return text if text.valid_encoding?

      named = text.b[ENCODING]
      found = Encoding.find(named) if named && Encoding.name_list.any? { _1.casecmp?(named) }
      return text.scrub if found.nil? || found == Encoding::UTF_8 || !found.ascii_compatible? || !text.dup.force_encoding(found).valid_encoding?

      text.b.sub(ENCODING, "utf-8").force_encoding(found).encode(Encoding::UTF_8, invalid: :replace, undef: :replace)
    end

    # @rbs root: String
    # @rbs patterns: Array[String]
    # @rbs rendering: bool
    #: (String, Array[String], ?rendering: bool) -> Inputs
    def self.read(root, patterns, rendering: false)
      paths = patterns.flat_map { Dir.glob(_1, base: root) }.uniq.reject { _1.start_with?(OUTPUT) }.sort
      paths = paths.select { File.file?(File.join(root, _1)) }
      files = digests(root, paths)
      new(digest: digest_of(files), patterns: patterns, files: files, rendering: rendering ? digests(root, code(root) - paths) : nil)
    end

    # @rbs root: String
    # @rbs paths: Array[String]
    #: (String, Array[String]) -> Hash[String, String]
    def self.digests(root, paths) = paths.to_h { [_1, Digest::SHA256.file(File.join(root, _1)).hexdigest] }

    # Every Ruby file that may render a page: the ones at the top of the app
    # and the ones below its folders, less the folders that hold none.
    # @rbs root: String
    #: (String) -> Array[String]
    def self.code(root)
      folders = Dir.children(root).reject { ASIDE.include?(_1) || _1.start_with?(".") }
      paths = Dir.glob("*.rb", base: root) + folders.flat_map { |folder| Dir.glob("#{folder}/**/*.rb", base: root) }
      paths.uniq.select { File.file?(File.join(root, _1)) }.sort
    end

    # @rbs files: Hash[String, String]
    #: (Hash[String, String]) -> String
    def self.digest_of(files)
      Digest::SHA256.hexdigest(files.sort.map { |path, sha| "#{path}\0#{sha}\n" }.join)
    end

    # Whether a change to the file can change the signatures only.
    # @rbs path: String
    #: (String) -> bool
    def self.signature_only?(path)
      SIGNATURES.any? { File.fnmatch?(_1, path, File::FNM_PATHNAME | File::FNM_EXTGLOB) }
    end

    # Whether the file, by its path from the app root, lies in a directory
    # the app autoloads from: Reflect added a pattern for each, and the
    # rest of the patterns are fixed. A file the boot required is named by
    # its path, with no wildcard, and is no directory.
    # @rbs path: String
    #: (String) -> bool
    def autoloaded?(path) = (patterns - FACTS - PLAIN - SIGNATURES).any? { _1.include?("*") && !_1.start_with?(LIBRARY) && File.fnmatch?(_1, path, File::FNM_PATHNAME) }

    # The same patterns, read again from the app root.
    # @rbs root: String
    #: (String) -> Inputs
    def reread(root) = Inputs.read(root, patterns, rendering: !rendering.nil?)

    # The same with the files of more patterns.
    # @rbs root: String
    # @rbs more: Array[String]
    #: (String, Array[String]) -> Inputs
    def and(root, more)
      added = Inputs.read(root, more - patterns)
      all = added.files.merge(files).sort.to_h
      with(digest: Inputs.digest_of(all), patterns: patterns | more, files: all)
    end

    # Every file, in path order, that the two disagree on: changed, added,
    # or removed.
    # @rbs other: Inputs
    #: (Inputs) -> Array[String]
    def changes_since(other)
      mine = files.merge(rendering || {})
      others = other.files.merge(other.rendering || {})
      (mine.keys | others.keys).sort.select { mine[_1] != others[_1] }
    end

    #: () -> Hash[Symbol, untyped]
    def to_h = { digest: digest, patterns: patterns, files: files, rendering: rendering }
  end
end
