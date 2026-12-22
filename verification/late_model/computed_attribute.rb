require "test_helper"
class LateColumnName < Minitest::Test
  def test_macro
    Dir.mktmpdir do |root|
      Shop.copy(root,database: true)
      FileUtils.rm_f(File.join(root,Sigfactory::Workspace::FACTS))
      op = ENV.fetch("OP","join")
      argument = {"join" => '%w[placed at].join("_")', "plain" => ":placed_at", "cross" => "key", "control" => ":note"}.fetch(op)
      Probe.write(root,"app/models/installer.rb","class Installer\n  def self.run(key) = Order.attribute(#{argument}, :integer)\nend\n")
      Probe.write(root,"app/models/start.rb","class Start\n  def self.go = Installer.run(#{op == "cross" ? ":placed_at" : "nil"})\nend\n")
      script = <<~SRC
        require "./config/environment"
        Rails.application.eager_load!
        Start.go
        puts Order.new(placed_at: "2024-01-01").placed_at.class.name
      SRC
      out,err,ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:root) }
      assert ok.success?,err
      code,msg,err=Shop.sigfactory(root,"rbs")
      assert_equal 0,code,msg+err
      row = File.readlines(File.join(root,"sig/sigfactory/order.rbs")).grep(/def placed_at:/).first
      p [op,out.lines.last.strip,row]
      if op == "control"
        assert_equal "ActiveSupport::TimeWithZone",out.lines.last.strip
        assert_includes row, "::ActiveSupport::TimeWithZone?"
      else
        assert_equal "Integer",out.lines.last.strip
        assert_match(/-> (untyped|::Integer\??)$/,row)
      end
    end
  end
end
