# Run from the repo root with the locked grape group installed. ENTITIES=0 checks defaults.
require "test_helper"

class GrapeBoot < Minitest::Test
  def test_present_columns
    enabled = ENV.fetch("ENTITIES", "1") == "1"
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.grape_check_entities = true" } if enabled
      File.open(File.join(root,"Gemfile"),"a") { _1.puts "\ngem 'grape', '4.1.0'\ngem 'grape-entity','1.1.0'" }
      path = "app/api/orders_api.rb"
      Probe.write(root,"app/entities/order_entity.rb","class OrderEntity < Grape::Entity\n  expose :nmae\nend\n")
      Probe.write(root,path,<<~SRC)
        class OrdersApi < Grape::API
          format :json
          get :ascii do
            "a"; present Order.new, with: OrderEntity
          end
          get :utf do
            "あ"; present Order.new, with: OrderEntity
          end
        end
      SRC
      Bundler.with_unbundled_env do
        ENV.delete("BUNDLE_FROZEN")
        assert system("bundle","lock","--local",chdir: root)
        lock = File.join(root, "Gemfile.lock")
        sums = File.readlines("Gemfile.lock").grep(/ sha256=/).to_h { |l| [l.split(" sha256=").first, l] }
        File.write(lock, File.read(lock).sub(/CHECKSUMS.*?BUNDLED WITH/m) { |part| part.lines.map { |line| sums.fetch(line.chomp, line) }.join })
        assert system("bundle","exec","ruby","-e",<<~SRC,chdir:root)
          require "./config/environment"
          require "rack/mock"
          %w[ascii utf].each do |name|
            begin
              Rack::MockRequest.new(OrdersApi).get("/"+name).status
              abort "expected missing attribute"
            rescue NoMethodError => e
              raise unless e.message.include?("nmae")
            end
          end
        SRC
      end

      FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
      code, msg, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, msg + err
      text = File.read(File.join(root, "sig/sigfactory/_endpoints.rbs"))
      assert_equal enabled, text.include?("def nmae:")
      code, msg, err = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts msg
      assert_equal(enabled ? 1 : 0, code, msg + err)
      assert_equal(enabled ? [4, 7] : [], msg.scan(%r{orders_api[.]rb:([0-9]+):.*nmae}).flatten.map(&:to_i))
    end
  end
end
