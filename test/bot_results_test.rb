# frozen_string_literal: true

require "test_helper"
require "sigfactory/ends/bot_results"

# Which defs a text shows to end every way in a raise. test/probes/bot-results
# holds what the text does not decide: another raise, and another def.
class BotResultsTest < Minitest::Test
  def ends(body) = Sigfactory::BotResults.of("class Desk\n  #{body}\nend\n")[2]

  def test_every_way_ends_in_a_raise
    [
      "def stop! = raise(\"x\")", "def stop! = fail", "def stop!(x) = x ? raise(\"a\") : raise(\"b\")", "def stop!\n  log 1\n  raise \"x\"\nend",
      "def stop!(x)\n  unless x\n    raise \"a\"\n  else\n    fail \"b\"\n  end\nend", "def stop!(x)\n  case x\n  when 1 then raise \"a\"\n  else raise \"b\"\n  end\nend",
      "def stop!\n  begin\n    (raise \"x\")\n  end\nend", "def self.stop! = raise(ArgumentError, \"x\")", "def stop!(x)\n  raise \"a\" if x\n  raise \"b\"\nend"
    ].each { assert_includes ends(_1), [], _1 }
  end

  def test_a_way_that_ends_in_a_call_on_self_names_it
    assert_equal [["oops"]], ends("def stop! = oops(\"raise\")")
    assert_equal [["log"], ["oops"]], ends("def stop!\n  log 1\n  oops # raise\nend")
    assert_equal [%w[oops other]], ends("def stop!(x) = x ? self.oops : other # raise")
  end

  def test_a_way_that_goes_on_or_a_form_that_may_give_a_value_is_left_out
    [
      "def stop!(x)\n  raise \"x\" if x\nend", "def stop!(x)\n  case x\n  when 1 then raise \"x\"\n  end\nend", "def stop! = other.raise(\"x\")", "def stop!(fail = 1) = fail",
      "def stop! = raise(yield)", "def stop!(&work) = raise(work.call)", "def stop!(&) = raise(\"x\")", "def stop!(...) = raise(...)", "def stop! = raise(super)", "def stop! = raise(Proc.new { 1 })",
      "def stop!\n  raise \"x\"\nrescue\n  1\nend", "def stop! = (raise \"x\" rescue 1)", "def stop!\n  raise \"x\"\nensure\n  return 1\nend", "def stop!\n  return 1 if @a\n  raise \"x\"\nend",
      "def stop! = catch(:a) { raise \"x\" }", "def stop! = raise(NotImplementedError)", "def stop! = raise(::NotImplementedError, \"x\")", "def stop! = 1 # raise",
      "def stop! = raise(\"x\"); def go = raise(\"x\")", "def stop! = @raise&.oops"
    ].each { assert_nil ends(_1), _1 }
  end

  # Where the question is only whether the body gives a value, a raise that
  # stands for a class below counts too.
  def test_the_defs_that_only_raise
    raising = ->(text) { Sigfactory::BotResults.raising(text) }
    assert_equal [[1, 1], [2, 4], [6, 6]], raising.("def a = raise(NotImplementedError)\ndef b\n  raise \"x\"\nend\ndef c = 1 # raise\ndef d = fail\ndef e = oops\ndef f(x) = x ? raise(\"x\") : 1\n")
    assert_empty raising.("def a = 1")
  end

  # The switch writes them, and a caller that stops on nil is then clean. A
  # method whose `bot` would refuse a caller that runs keeps its type.
  def test_a_project_with_the_switch_on
    Dir.mktmpdir do |root|
      File.write(File.join(root, "desk.gemspec"), "Gem::Specification.new { |s| s.name = \"desk\"; s.version = \"1\" }\n")
      FileUtils.mkdir_p([File.join(root, "lib"), File.join(root, "config")])
      File.write(File.join(root, "lib/desk.rb"), <<~APP)
        class Desk
          def stop!(text) = raise(ArgumentError, text)
          def halt = stop!("no")
          def self.quit = fail
          def open(name)
            halt if name.nil?
            name.to_s
          end
        end

        # The checker gives the local the type of the right side alone.
        class Late
          def wait!(text) = raise(text)
          def go(name = nil)
            name ||= wait!("no")
            name.upcase
          end
        end

        module Bell
          def ring = raise("a")
          def tone = pick
        end

        class Till
          include Bell
          def pick = raise("b")
        end

        class Box
          include Bell
          def ring = 5
          def pick = 5
        end
      APP
      Shop.sigfactory(root, "init")
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      types = lambda do
        status, out, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, status, err
        found = JSON.parse(File.read(File.join(root, ".sigfactory/results.json"))).fetch("methods").select { _1["type"] == "bot" }.map { "#{_1["owner"]}#{_1["singleton"] ? "." : "#"}#{_1["name"]}" }
        [found.sort, (out + err)[/^wrote bot.*$/]]
      end
      assert_equal [[], nil], types.call
      ENV["SIGFACTORY_BOT_RESULTS"] = "1"
      assert_equal [%w[::Desk#halt ::Desk#stop! ::Desk.quit ::Till#pick], "wrote bot for 4 methods that always raise"], types.call
    end
  ensure
    ENV.delete("SIGFACTORY_BOT_RESULTS")
  end
end
