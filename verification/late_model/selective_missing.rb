require "test_helper"
class DispatchMissing < Minitest::Test
  def test_known
    Dir.mktmpdir do |dir|
      Shop.copy(dir,database: true)
      FileUtils.rm_f(File.join(dir,Sigfactory::Workspace::FACTS))
      Probe.write(dir,"app/models/limited.rb",<<~SRC)
        class Limited
          def method_missing(name, *args)
            return 42 if name == :allowed
            super
          end
          def run
            Limited.new.total
          end
          def ok
            Limited.new.allowed
          end
          def typo
            Limited.new.totll
          end
        end
      SRC
      script = <<~SRC
        require "./config/environment"
        Rails.application.eager_load!
        abort unless Order.new.respond_to?(:total) && Limited.new.ok == 42
        [:run,:typo].each do |m|
          begin
            Limited.new.public_send(m)
            abort
          rescue NoMethodError => e
            puts e.name
          end
        end
      SRC
      out,err,ok=Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:dir) }
      assert ok.success?, err
      assert_equal %w[total totll], out.lines.last(2).map(&:strip)
      _,msg,log=Shop.sigfactory(dir,"check","--no-baseline","app/models/limited.rb")
      rows=msg.lines.grep(/^app\/models\/limited.rb:/)
      puts rows
      assert_equal [7,13], rows.map{_1.split(":")[1].to_i}.intersection([7,13]).sort, log
    end
  end
end
