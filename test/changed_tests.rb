# frozen_string_literal: true

require "open3"

# Which test files a change touches, for a run before a push (`bin/test
# --changed`): each test file the change writes, and for each file it writes
# under lib/ or bin/ the tests of its name, so lib/sigfactory/names/places.rb
# runs test/places_test.rb, test/places_shop_test.rb, and
# test/hegel/places_test.rb. CI runs every test, so a test left out here is
# late and never lost.
#
# Against the 38 rounds of CI that a test had ended by 2026-12-25, this
# holds the tests that failed in 17. Adding each test that names a changed
# constant would have held 26, with about half of all the test files.
module ChangedTests
  ROOT = File.expand_path("..", __dir__) #: String

  # The files that differ from where the branch left `base`, committed or not.
  # @rbs base: String
  #: (String, ?root: String) -> Array[String]
  def self.paths(base, root: ROOT)
    fork_point = git(root, "merge-base", base, "HEAD").first
    git(root, "diff", "--name-only", "--no-renames", fork_point.to_s) | git(root, "ls-files", "--others", "--exclude-standard")
  end

  # @rbs paths: Array[String]
  # @rbs tests: Array[String]
  #: (Array[String], Array[String]) -> Array[String]
  def self.among(paths, tests)
    names = paths.grep(%r{\A(lib|bin)/}).map { File.basename(_1, ".rb").tr("-", "_") }.uniq
    # These tests inspect the edits shared by the refusal rules, including
    # PipePids, which inherits the representation through TempPaths.
    if paths.include?("lib/sigfactory/filtered_lists.rb")
      names.concat(%w[asked_callbacks child_status compact_names leading_slices literal_rows literal_shapes match_values
                      own_readers pipe_pids saved_records string_streams temp_paths web_addresses])
    end
    tests.select do |test|
      name = File.basename(test, "_test.rb")
      paths.include?(test) || names.any? { name == _1 || name.start_with?("#{_1}_") }
    end
  end

  # The CLI prints an exact count of shipped assumptions. A contract
  # can move it without changing the CLI or the test of saved reads.
  #: (Array[String]) -> bool
  def self.assumptions?(paths)
    paths.any? { _1.start_with?("lib/sigfactory/contracts/") }
  end

  #: (Array[String]) -> Array[String]
  def self.files(paths)
    tests = Dir["test/**/*_test.rb", base: ROOT].reject { _1.include?("/fixture/") }.sort
    among(paths, tests).map { File.join(ROOT, _1) }
  end

  #: (String, *String) -> Array[String]
  def self.git(root, *arguments)
    out, err, status = Open3.capture3("git", *arguments, chdir: root)
    raise "git #{arguments.join(" ")} failed: #{err}" unless status.success?

    out.lines(chomp: true)
  end
  private_class_method :git
end
