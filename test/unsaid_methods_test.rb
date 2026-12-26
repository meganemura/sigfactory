# frozen_string_literal: true

require "test_helper"

# The methods of a library's class that the checked code calls and no
# signature declares: which ones the app is asked about, and the check of a
# booted shop.
class UnsaidMethodsTest < Minitest::Test
  NET = <<~RBS
    module Kernel
      def puts: (*untyped) -> void
    end
    module Net
      class Reply
        def body: () -> String
      end
      class Said
        def initialize: (String) -> void
      end
      class Made
        def self.new: (String) -> instance
      end
      class Listed[T]
      end
      module Header
      end
    end
    module Process
      def self.wait: () -> Integer
    end
  RBS

  def asked(text, own: "class Order\nend")
    declared = Sigfactory::Declarations.new.add(RBS::Parser.parse_signature(own).last, app: true)
    declared.absorb(Sigfactory::Declarations.new.add(RBS::Parser.parse_signature(NET).last).entries)
    Sigfactory::UnsaidMethods.of({ "app/a.rb" => text }, declared).map { "#{_1.owner}#{_1.singleton ? "." : "#"}#{_1.name}" }
  end

  def test_which_methods_the_app_is_asked_about
    new = ["Net::Reply.new", "Net::Reply#initialize"]
    assert_equal new, asked("Net::Reply.new(1)")
    assert_equal new, asked("module Net\n  class Order\n    def go = Reply.new(1)\n  end\nend\n")
    assert_equal ["Net::Reply#start", "Net::Reply#other"], asked("class Net::Reply\n  def go\n    start\n    body\n    puts 1\n    self.class\n    other.stop\n  end\nend\n")
    ["Net::Reply.new", "Net::Said.new(1)", "Net::Made.new(1)", "Net::Listed.new(1)", "Net::Header.new(1)", "Reply.new(1)", "net::Reply.new(1)", "Order.new(1)",
     "class Net::Reply\n  def self.go = start\n  start\n  class << self\n    def go = start\n  end\nend", "class Order\n  def go = start\nend"].each { assert_empty asked(_1), _1 }
    assert_empty asked("Net::Reply.new(1)", own: "class Net::Reply\n  def initialize: (Integer) -> void\nend")
  end

  def test_the_app_is_asked_about_the_methods_of_kernel_on_process
    assert_equal ["Process.spawn", "Process.exit!"], asked("Process.spawn(\"ls\")\n::Process.exit!\nProcess.wait\nspawn(\"ls\")\nProcess.warn(1)\nJob::Process.fork\nprocess.fork\n")
    assert_empty asked("Process.spawn(\"ls\")", own: "module Process\n  def self.spawn: (*untyped) -> Integer\nend")
    assert_empty asked("module Job\n  Process.spawn(\"ls\")\nend\n", own: "module Job::Process\nend")
  end

  # Each type is the one Ruby's signatures give the method of Kernel, and
  # Process lacks it there still.
  def test_the_types_on_process_are_those_of_kernel
    builder = RBS::DefinitionBuilder.new(env: RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names)
    kernel = builder.build_singleton(RBS::TypeName.parse("::Kernel"))
    process = builder.build_singleton(RBS::TypeName.parse("::Process"))
    Sigfactory::UnsaidMethods::PROCESS.each do |name, types|
      written = types.map { RBS::Parser.parse_method_type(_1).to_s }
      assert_equal kernel.methods.fetch(name.to_sym).method_types.map(&:to_s), written, name
      assert_predicate process.methods.fetch(name.to_sym), :private?, name
      assert_equal [[:rest]], Process.method(name).parameters unless name == "fork"
    end
  end

  # The methods the booted app has go, and each mistake stays.
  def test_the_check_reads_what_the_app_answers
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "app/services/replies.rb"), <<~RUBY)
        require "net/http"

        class Replies
          def right = Net::HTTPResponse.new("1.1", "200", "OK")
          def wrong = Net::HTTPResponse.new("1.1", "200")
          def misspelled = Net::HTTPResponse.new("1.1", "200", "OK").cdoe
          def lock = Mutex.new(1)
        end

        class Starts
          def go = Process.spawn("ls") + 1
          def wrong = Process.spawn("ls").upcase
          def stop = Process.exit!(1)
        end

        module Net
          class HTTP
            def restart
              do_start
              do_strat
            end
          end
        end
      RUBY
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/services/replies.rb")
      found = out.lines.grep(/replies\.rb/).map { _1[/rb:(\d+)/, 1].to_i }
      assert_equal [5, 6, 7, 12, 20], found, out + err
    end
  end
end
