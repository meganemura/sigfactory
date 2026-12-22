require "test_helper"
class GuardFailure < Minitest::Test
  def test_real_error
    Dir.mktmpdir do |root|
      Shop.copy(root,database:true)
      File.open(File.join(root,"config/sigfactory.rb"),"a"){_1.puts "\nSigfactory.infer_types = true"}
      path = "app/models/guard_value.rb"
      Probe.write(root,path,<<~SRC)
        class GuardValue
          def name = "a"
          def up = name&.upcase
          def bad = up&.even?
          def valid = up&.downcase
        end
      SRC
      script = <<~SRC
        require "./config/environment"
        abort unless GuardValue.new.valid == "a"
        begin
          GuardValue.new.bad
        rescue NoMethodError => e
          puts e.name, e.receiver
        end
      SRC
      out,err,ok=Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:root) }
      assert ok.success?,err
      assert_equal %w[even? A],out.lines.last(2).map(&:strip)
      _,report,log=Shop.sigfactory(root,"check","--no-baseline",path)
      puts File.read(File.join(root,"sig/sigfactory/guard_value.rbs"))
      puts report.lines.grep(/guard_value/)
      assert report.lines.any? { _1.start_with?("#{path}:4:") && _1.include?("even?") },log
    end
  end
end
