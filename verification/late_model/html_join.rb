require "test_helper"
require "open3"
class HtmlJoin < Minitest::Test
  def test_join
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = true" }
      clean = ENV["CLEAN"] == "1"
      Probe.write(root,"app/helpers/labels_helper.rb", <<~SRC)
        module LabelsHelper
          include ActionView::Helpers::OutputSafetyHelper
          class Text < String
            #{ "def html_safe = 42" unless clean }
          end
          class Pieces < Array
            def flatten(*) = dup
            def join(*) = Text.new("hi")
          end
          def join_pieces(x) = safe_join(x)
          def join_custom = safe_join(Pieces.new)
          def join_fixed = safe_join(["ok"])
          def outer = join_pieces(Pieces.new)
        end
      SRC
      script = <<~SRC
        require "./config/environment"
        Rails.application.eager_load!
        v = ActionController::Base.helpers.dup.extend(LabelsHelper)
        a = LabelsHelper::Pieces.new
        puts JSON.generate([a.flatten.is_a?(Array), a.join.is_a?(String),*[v.join_pieces(a),v.join_custom,v.join_fixed,v.outer].map { |value| value.is_a?(Integer) ? value : value.class.name }])
      SRC
      out,err,status = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:root) }
      assert status.success?,err
      p actual = JSON.parse(out.lines.last)
      buffer = "ActiveSupport::SafeBuffer"
      assert_equal clean ? [true,true,buffer,buffer,buffer,buffer] : [true,true,42,42,buffer,42], actual
      code,msg,err = Shop.sigfactory(root,"rbs")
      assert_equal 0,code,msg+err
      rows = File.read(File.join(root,"sig/sigfactory/labels_helper.rbs"))
      puts rows
      if clean
        assert_match(/def join_fixed: .*-> ::ActiveSupport::SafeBuffer/, rows)
        return
      end
      refute_match(/def (join_pieces|join_custom|outer): .*-> ::ActiveSupport::SafeBuffer/,rows)
    end
  end
end
