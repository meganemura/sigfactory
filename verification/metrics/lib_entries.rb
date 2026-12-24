# frozen_string_literal: true

# Holds which constants of lib/ the code of verification/ names. lib/ never
# loads verification/, but the other way there is no wall, so without a rule
# each file of lib/ slowly becomes one that nobody can change alone.
#
# Shared code here goes through ENTRIES. Three kinds of file may name any
# constant, since each is about one file of lib/ and moves with it: a test, a
# conformance, and a contract under contracts/gems/ or contracts/shapes/.
# What else names another constant is a row of lib_entries.txt, one
# "Constant path" a line. A row whose use is gone fails too, so the list only
# gets shorter unless a change adds a row by hand, where its review sees it.
#
#   ruby metrics/lib_entries.rb           prints the uses that need a row
#   ruby metrics/lib_entries.rb --check   fails where they and the list differ
module LibEntries
  # What a run is made of, stage by stage, and the values that Project
  # answers with. A name goes in here only when several areas need it.
  ENTRIES = %w[
    CLI Workspace Reflect Facts Declarations Contracts Outline Project ScarpProject UntypedCall NotChecked
    Results Parameters Signatures
  ].freeze

  # The folders of lib/sigfactory/ are no part of a constant, so the first name
  # after Sigfactory is the one to ask about.
  NAME = /\bSigfactory::([A-Z]\w*)/

  # A module that verification/ itself puts under Sigfactory is not lib's.
  OWN = %w[Semantics].freeze

  def self.about_one_file?(path)
    path.end_with?("_test.rb", "conformance.rb") || path.start_with?("contracts/gems/", "contracts/shapes/")
  end

  # The rows that the texts ask for. A line that is only a comment names
  # nothing; a constant in a string does, since scripts are run from strings.
  def self.rows(texts)
    texts.reject { |path, _| about_one_file?(path) }.flat_map { |path, text|
      code = text.lines.reject { _1.match?(/\A\s*#/) }.join
      (code.scan(NAME).flatten.uniq - ENTRIES - OWN).map { "#{_1} #{path}" }
    }.sort
  end

  # What to say of the rows that the texts ask for and the ones in the list.
  def self.problems(asked, listed)
    (asked - listed).map { "#{_1}: this use of lib/ is not an entry. Go through one of #{ENTRIES.join(", ")}, or add the line to metrics/lib_entries.txt" } +
      (listed - asked).map { "#{_1}: no longer used. Take the line out of metrics/lib_entries.txt" }
  end
end

if $PROGRAM_NAME == __FILE__
  root = File.expand_path("..", __dir__)
  paths = IO.popen(["git", "ls-files", "--cached", "--others", "--exclude-standard", "*.rb"], chdir: root, &:readlines).map(&:chomp)
  asked = LibEntries.rows(paths.select { File.file?(File.join(root, _1)) }.to_h { [_1, File.read(File.join(root, _1), encoding: "UTF-8")] })
  if ARGV == ["--check"]
    problems = LibEntries.problems(asked, File.readlines(File.join(__dir__, "lib_entries.txt"), chomp: true))
    warn(problems)
    exit(problems.empty?)
  end
  puts asked
end
