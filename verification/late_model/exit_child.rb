require "test_helper"
require "open3"
class ExitChild < Minitest::Test
  def test_inherited
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = true" }
      Probe.write(root,"app/models/label_reader.rb", <<~SRC)
        class LabelReader
          def flag = true
          def maybe(x)
            if flag
              raise
            else
              x.title
            end
          end
          def always(x) = x.title
        end
      SRC
      form = ENV.fetch("FORM","lib")
      dir = form.start_with?("checked") ? "app/models" : "lib"
      Probe.write(root,"#{dir}/child_reader.rb", <<~SRC)
        class ChildReader < LabelReader
          #{if form.end_with?("config")
              "include ActiveSupport::Configurable; config_accessor :raise; self.raise = :ok"
            elsif form != "plain"
              "def raise = :ok"
            end}
        end
      SRC
      script = <<~SRC
        require "./config/environment"
        Rails.application.eager_load!
        require "./#{dir}/child_reader"
        begin; p ChildReader.new.maybe(nil); rescue RuntimeError; p :raised; end
      SRC
      out,err,status = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:root) }
      assert status.success?,err
      assert_equal form == "plain" ? ":raised" : ":ok", out.lines.last.strip
      code,msg,err = Shop.sigfactory(root,"rbs")
      assert_equal 0,code,msg+err
      rows = File.read(File.join(root,"sig/sigfactory/label_reader.rbs"))
      puts rows
      assert_match(/def always: .*_Needs_title/,rows)
      refute_match(/def maybe: .*_Needs_title/,rows) unless form == "plain"
    end
  end
end
