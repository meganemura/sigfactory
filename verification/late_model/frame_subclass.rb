# Run with bundle exec ruby -Itest PATH. Each external library gets its own boot.
require "test_helper"
require "open3"

class FrameSubclass < Minitest::Test
  ["Proc", "Parent", "Mixin"].each_with_index do |expr, i|
    define_method("test_path_#{i}") do
      Dir.mktmpdir do |lib|
        Dir.mktmpdir do |root|
          Shop.copy(root, database: true)
          file = File.join(lib, "frames.rb")
          File.write(file, <<~SRC)
            module Frames
              class Parent < Proc
              end
              #{"module Mixin" if expr == "Mixin"}
              #{"class Child < #{expr}" unless expr == "Mixin"}
                #{ENV["SAME_LINE"] == "1" ? "def unrelated = 1; " : ""}def frame = binding
              end
              #{"class Child < Proc; include Mixin; end" if expr == "Mixin"}
              def self.run(&block) = Child.new(&block).frame.local_variable_set(:size,nil)
            end
          SRC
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
