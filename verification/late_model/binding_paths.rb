# Run with bundle exec ruby -Itest PATH. Each external library gets its own boot.
require "test_helper"
require "open3"

class BindingPaths < Minitest::Test
  ["block.send(:public_send, :binding)", ":binding.to_proc.call(block)",
   ENV["ALIAS_BLOCK"] == "1" ? "(copy = block; copy.instance_eval { binding })" : "block.instance_eval { binding }", "[block].map(&:binding).first"].each_with_index do |expr, i|
    define_method("test_path_#{i}") do
      Dir.mktmpdir do |lib|
        Dir.mktmpdir do |root|
          Shop.copy(root, database: true)
          file = File.join(lib, "frames.rb")
          File.write(file, "module Frames\n  def self.run(&block) = #{expr}.local_variable_set(:size,nil)\nend\n")
          Probe.write(root, "config/initializers/frames.rb", "require #{file.inspect}\n")
          File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = true" }
          Probe.write(root, "app/models/tally.rb", <<~SRC)
            class Tally
              def total
                size = 1
                Frames.run { size }
                size
              end
            end
          SRC
          script = 'require "./config/environment"; abort unless Tally.new.total.nil?'
          _, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
          assert ok.success?, err
          %w[facts rbs].each do |step|
            code, msg, err = Shop.sigfactory(root, step)
            assert_equal 0, code, msg + err
          end
          writer = JSON.parse(File.read(File.join(root,".sigfactory/facts.json")))["binding_writer"]
          line = File.readlines(File.join(root,"sig/sigfactory/tally.rbs")).grep(/def total:/).fetch(0)
          p [expr, writer, line.strip]
          assert_equal "untyped", line.split(" -> ").last.strip
        end
      end
    end
  end
end
