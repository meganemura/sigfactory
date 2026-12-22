require "test_helper"
class MissingStruct < Minitest::Test
  def test_missing
    Dir.mktmpdir do |dir|
      Shop.copy(dir,database: true)
      FileUtils.rm_f(File.join(dir,Sigfactory::Workspace::FACTS))
      path = "app/models/limited.rb"
      Probe.write(dir,path,<<~SRC)
        class Limited
          def initialize = @data = Struct.new(:total).new(7)
          def method_missing(name, *args)
            @data[name]
          end
          def bad = Limited.new.totla
          def good = Limited.new.total
        end
      SRC
      script = <<~SRC
        require "./config/environment"
        abort unless Limited.new.good == 7
        begin
          Limited.new.bad
        rescue NameError => e
          puts e.message
        end
      SRC
      out,err,ok=Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:dir) }
      assert ok.success?,err
      assert_match(/totla/,out)
      _,msg,log=Shop.sigfactory(dir,"check","--no-baseline",path)
      puts msg
      assert msg.lines.any? { _1.start_with?("#{path}:6:") }, log
    end
  end
end
