# frozen_string_literal: true

require "test_helper"
require "open3"

# What `sigfactory rbs --since REF` prints of a change: the signatures of the
# methods it touches on both sides, where a value with no type comes from,
# and the calls outside the change that a new result reaches.
class PatchedSignaturesTest < Minitest::Test
  DESK = <<~RUBY
    class Desk
      def initialize(names) = @names = names

      def self.open = new(["ann", "bo"])

      def first_name = "ann"

      def size = @names.size

      def gone = 1

      private

      def title(text) = text.to_s
    end
  RUBY

  def test_conditional_names_do_not_select_a_body_for_the_diff
    code = <<~RUBY
      class Desk
        def title = 1
        if alternate?
          def title = 2
        else
          def self.label = 3
        end
      end
    RUBY
    names = Set.new
    defs = Sigfactory::PatchedSignatures.defs({ "lib/desk.rb" => code }, possible: names)
    assert_equal Set["Desk#title", "Desk.label"], names
    assert_equal ["def title = 1"], defs.values.map { _1.node.slice }
  end

  def test_constant_paths_ignore_layout_and_keep_absolute_names
    code = <<~RUBY
      module Outer
        class Area:: Desk
          def title = 1
        end
        class ::Area:: Desk
          def label = 2
        end
        class factory::Desk
          def other = 3
        end
      end
    RUBY
    definitions = Sigfactory::PatchedSignatures.defs({ "lib/desk.rb" => code })
    assert_equal [["::Outer::Area::Desk", "title"], ["::Area::Desk", "label"]], definitions.keys
  end

  def test_a_change_in_the_words_of_its_signatures
    Dir.mktmpdir do |root|
      File.write(File.join(root, "desk.gemspec"), "Gem::Specification.new { |s| s.name = \"desk\"; s.version = \"1\"; s.summary = \"d\"; s.authors = [\"d\"]; s.files = [] }\n")
      write(root, "lib/desk.rb", DESK)
      write(root, "lib/clerk.rb", "class Clerk\n  def call_out = Desk.open.first_name.upcase\n\n  def twice = Desk.open.size * 2\nend\n")
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "\nSigfactory.infer_types = true\n", mode: "a")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      commit(root)

      status, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      assert_equal [0, ""], [status, out], err

      # A comment and a line further down are no change of a method.
      moved = DESK.sub("  def size", "  # How many.\n  def size")
      changed = moved.sub("def first_name = \"ann\"", "def first_name = @names.empty? ? nil : \"ann\"")
                     .sub("  def gone = 1\n\n", "").sub("private\n", "private\n\n  def names_in(path)\n    text = JSON.parse(File.read(path))\n    text\n  end\n")
      write(root, "lib/desk.rb", changed)
      status, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      assert_equal 1, status, err
      assert_equal <<~TEXT, out
        ```diff
        # lib/desk.rb
         class Desk
        -  def first_name: () -> String
        +  def first_name: () -> (String | nil)
        -  def gone: () -> Integer
        +  private def names_in: (untyped path) -> untyped
             # path: not known: no call the checker read reaches it
             # returns from `JSON.parse(File.read(path))` (lib/desk.rb:14)
         end
        ```

        Changed with them, though their code did not:

        ```diff
        # lib/clerk.rb
         class Clerk
        -  def call_out: () -> String
        +  def call_out: () -> untyped
             # returns from `Desk.open.first_name.upcase` (lib/clerk.rb:2)
         end
        ```

        `Desk#first_name` may now give `nil`, and these calls outside the change take it:
        - lib/clerk.rb:2 `def call_out = Desk.open.first_name.upcase`

        Lost their type though the change does not edit them:

        - lib/clerk.rb:2: the result of Clerk#call_out was `String` and is untyped
          from `Desk.open.first_name.upcase` (lib/clerk.rb:2)

        Give the value a type where it is made. Where that cannot be done, write the type in a file under sig/, and sigfactory holds the code to it:

        ```rbs
        class ::Clerk
          def call_out: () ?{ (?) -> untyped } -> ::String
        end
        ```
      TEXT
    end
  end

  def test_a_ref_that_git_does_not_know
    Dir.mktmpdir do |root|
      status, _, err = Shop.sigfactory(root, "rbs", "--since", "no-such-ref")
      assert_equal 2, status
      assert_match(/no commit that no-such-ref and HEAD share/, err)
    end
  end

  private

  def write(root, path, text)
    full = File.join(root, path)
    FileUtils.mkdir_p(File.dirname(full))
    File.write(full, text)
  end

  def commit(root)
    [%w[init -q], %w[add -A], %w[-c user.name=Shop -c user.email=shop@example.com -c commit.gpgsign=false commit -q -m base]].each do |command|
      out, status = Open3.capture2e("git", "-C", root, *command)
      assert_predicate status, :success?, out
    end
  end
end
