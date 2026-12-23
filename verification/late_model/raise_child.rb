require "test_helper"
require "open3"
class RaiseCheck < Minitest::Test
  def test_result
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = true" }
      form = ENV.fetch("FORM")
      patch = {
        "literal" => %q{include ActiveSupport::Configurable; class_eval "config_accessor :raise"; self.raise = :kept},
        "local" => %q{include ActiveSupport::Configurable; code = "config_accessor :raise"; class_eval code; self.raise = :kept},
        "method" => %q{class_eval "def raise = :kept"},
        "escaped" => %q{include ActiveSupport::Configurable; config_accessor :"ra\x69se"},
        "setter" => "include ActiveSupport::Configurable; def self.reader=(name); config_accessor name; end; ChildTally.reader = :raise; self.raise = :kept",
        "value" => "include ActiveSupport::Configurable; config_accessor(Struct.new(:x).new.x = :raise); self.raise = :kept",
        "nested" => "send(:public_send, :define_method, :raise) { |*| :kept }",
        "config" => "include ActiveSupport::Configurable; config_accessor :raise; self.raise = :kept",
        "direct" => "define_method(:raise) { |*| :kept }",
        "plain" => ""
      }.fetch(form)
      Probe.write(root,"app/models/tally.rb", <<~SRC)
        class Tally
          def get(n = 1)
            if n == 0
              1
            else
              raise
            end
          end
        end
      SRC
      Probe.write(root,"lib/child_tally.rb","class ChildTally < Tally\n  #{patch}\nend\n")
      out,err,status = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",'require "./config/environment"; Rails.application.eager_load!; require "./lib/child_tally"; p ChildTally.new.get(0); p (ChildTally.new.get rescue :raised)',chdir:root) }
      assert status.success?,err
      p form: form, runtime: out.lines.last(2)
      assert_equal ["1", {"plain" => ":raised", "escaped" => "nil"}.fetch(form, ":kept")], out.lines.last(2).map(&:strip)
      code,msg,err = Shop.sigfactory(root,"rbs")
      assert_equal 0,code,msg+err
      signature = File.readlines(File.join(root,"sig/sigfactory/tally.rbs")).find { _1.include?("def get:") }
      puts signature
      expected = form == "plain" && ENV["SIGFACTORY_BRANCH_ENDS"] != "0" ? "::Integer" : "untyped"
      assert_equal expected, signature.strip.split.last
    end
  end
end
