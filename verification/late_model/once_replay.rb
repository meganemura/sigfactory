require "test_helper"
require "open3"
class OnceReplay < Minitest::Test
  def test_once
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = true" }
      forms = {
        plain: "x.title",
        lambda_abort: "Order.transaction { -> { raise ActiveRecord::Rollback }.call; x.title }",
        tap_abort: "Order.transaction { self.tap { raise ActiveRecord::Rollback }; x.title }",
        mutex_abort: "Order.transaction { Mutex.new.synchronize { raise ActiveRecord::Rollback }; x.title }",
        direct_abort: "Order.transaction { raise ActiveRecord::Rollback; x.title }",
        ordinary: 'Order.transaction { x.title }',
        rollback: 'Order.transaction { raise ActiveRecord::Rollback unless x; x.title }',
        skipped: 'Order.transaction { next unless x; x.title }',
        broken: 'Order.transaction { break unless x; x.title }',
        jumped: 'Order.transaction { next if flag; x.title }',
        nested: 'Order.transaction { Order.transaction { raise ActiveRecord::Rollback }; x.title }',
        lexical: 'self.tap { |x| x.title }',
        tap_plain: 'self.tap { x.title }',
        tap_break: 'self.tap { break if flag; x.title }',
        early: 'self.then { return :ok if flag; x.title }',
        via_ensure: 'self.then { begin; x.title; ensure; next :ok; end }',
        locked: 'Mutex.new.synchronize { x.title }'
      }
      forms.delete_if { |name, _| name.to_s.end_with?("_abort") } unless ENV["EXTERNAL"] == "1"
      forms.select! { |name, _| ENV.fetch("ONLY").split(",").include?(name.to_s) } if ENV["ONLY"]
      src = +"class OnceReader\n  def flag = true\n  def title = :ok\n"
      calls = {}
      forms.each do |label, expr|
        src << "  def #{label}(x) = #{expr}\n"
        calls[src.lines.length + 1] = label.to_s
        src << "  def call_#{label} = #{label}(nil)\n" unless ENV["EXTERNAL"] == "1"
      end
      src << "end\n"
      path = "app/models/once_reader.rb"
      Probe.write(root,path,src)
      script = <<~SRC
        require "./config/environment"
        Rails.application.eager_load!
        reader = OnceReader.new
        errors = #{forms.keys.inspect}.select do |name|
          begin
            ENV["EXTERNAL"] == "1" ? reader.public_send(name,nil) : reader.public_send("call_" + name.to_s)
            false
          rescue NoMethodError => e
            raise unless e.receiver.nil? && e.name == :title
            true
          end
        end
        puts JSON.generate(errors)
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:root) }
      assert ok.success?, err
      actual = JSON.parse(out.lines.last)
      p actual: actual
      assert_equal %w[plain ordinary nested tap_plain locked] & forms.keys.map(&:to_s), actual
      code, msg, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, msg+err
      text = File.read(File.join(root,"sig/sigfactory/once_reader.rbs"))
      puts text.lines.grep(/Needs/)
      if ENV["EXTERNAL"] == "1"
        required = text.scan(/def (\w+): \(::Sigfactory::_Needs_title x\)/).flatten
        p missed: actual - required, overrequired: required - actual
        assert_empty required - actual
        assert_includes required, "plain" if actual.include?("plain")
        if ENV["SOUND_ONLY"] != "1"
          assert_equal actual.sort, required.sort
        end
        return
      end
      code,msg,err = Shop.sigfactory(root,"check","--no-baseline",path)
      puts msg
      assert_includes [0,1],code,err
      warned = msg.scan(/once_reader\.rb:(\d+):/).flatten.filter_map { calls[_1.to_i] }.uniq
      p warned: warned, missed: actual - warned
      assert_empty warned - actual
      assert_includes warned, "plain" if actual.include?("plain") && ENV["SIGFACTORY_INTERFACES"] == "1"
    end
  end
end
