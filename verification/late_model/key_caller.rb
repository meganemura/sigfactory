require "test_helper"
require "open3"

require_relative "key_evidence"

class KeyCaller < Minitest::Test
  include KeyEvidence

  def test_observation
    rows = [false, true].map do |infer|
      Dir.mktmpdir do |root|
        Shop.copy(root, database: true)
        File.open(File.join(root, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.infer_types = #{infer}" }
        Probe.write(root, "app/models/key_reader.rb", <<~SRC)
          class KeyReader
            def through(**rest) = consume(rest.keys.fetch(0))
            private
            def consume(value) = value
          end
        SRC
        path = "app/models/key_client.rb"
        Probe.write(root, path, <<~SRC)
          class KeyClient
            def valid = KeyReader.new.through(**{"x" => 1}).bytes
            def broken = KeyReader.new.through(**{"x" => 1}).id2name
            def control = :x.bytes
          end
        SRC
        script = <<~SRC
          require "./config/environment"
          client = KeyClient.new
          abort unless client.valid == [120]
          {broken: ["x", :id2name], control: [:x, :bytes]}.each do |method, expected|
            begin
              client.public_send(method)
              abort
            rescue NoMethodError => e
              abort unless [e.receiver, e.name] == expected
            end
          end
        SRC
        _, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
        assert ok.success?, err
        code, msg, err = Shop.sigfactory(root, "check", "--no-baseline", path)
        assert_includes [0, 1], code, msg + err
        puts msg
        sig = File.read(File.join(root, "sig/sigfactory/key_reader.rbs"))
        warned = msg.scan(/key_client\.rb:(\d+):/).flatten.map(&:to_i).uniq.sort
        evidence = classify(sig, {through: String, consume: String, [:consume, 0] => String})
        p [infer, evidence, warned]
        assert_empty evidence.select { |_, value| [:missing, :ambiguous].include?(value) }
        warned
      end
    end
    rows.each do |warned|
      assert_includes warned, 4
      refute_includes warned, 2
    end
  end
end
