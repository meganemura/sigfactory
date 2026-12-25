# frozen_string_literal: true

require "test_helper"

# The nil that a test may pass, in a booted shop whose tests are checked: the
# check says nothing of it where sigfactory left it out of the type itself, and
# says it of a method of the same name whose signature the app wrote by hand.
class LentNilsShopTest < Minitest::Test
  FILES = {
    "Steepfile" => "target :app do\n  signature \"sig\"\n  check \"app\"\nend\n",
    "app/services/sealer.rb" => "class Sealer\n  def zseal(customer) = customer.email\nend\n",
    "app/services/signer.rb" => "class Signer\n  def initialize(customer) = @email = customer.email\nend\n",
    "app/jobs/seal_job.rb" => "class SealJob < ActiveJob::Base\n  def perform(customer) = customer.email\nend\n",
    "app/services/old_sealer.rb" => "class OldSealer\n  def zseal(customer) = customer.nil? ? \"none\" : customer.email\nend\n",
    "app/services/old_signer.rb" => "class OldSigner\n  def initialize(customer) = @email = customer&.email\nend\n",
    "app/services/sealing.rb" => <<~RUBY,
      class Sealing
        def run
          Sealer.new.zseal(Customer.first!)
          Signer.new(Customer.first!)
          SealJob.perform_later(Customer.first!)
        end
      end
    RUBY
    "sig/old_sealer.rbs" => "class OldSealer\n  def zseal: (::Customer customer) -> ::String?\nend\n",
    "sig/old_signer.rbs" => "class OldSigner\n  @email: ::String?\n\n  def initialize: (::Customer customer) -> void\nend\n",
    "test/sealer_test.rb" => <<~RUBY
      require "test_helper"

      class SealerTest < ActiveSupport::TestCase
        setup { @customer = Customer.first }

        test("seals") { Sealer.new.zseal(@customer) }
        test("signs") { Signer.new(@customer) }
        test("seals later") { SealJob.perform_later(@customer) }
        test("seals now") { SealJob.new.perform(@customer) }
        test("seals as before") { OldSealer.new.zseal(@customer) }
        test("signs as before") { OldSigner.new(@customer) }
        test("seals both") { [Sealer.new.zseal(@customer), OldSealer.new.zseal(@customer)] }
      end
    RUBY
  }.freeze

  def test_only_the_nil_that_sigfactory_left_out
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FILES.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.infer_types = true\nSigfactory.check_tests = true\n", mode: "a")

      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_includes File.read(File.join(dir, "sig/sigfactory/sealer.rbs")), "def zseal: (::Customer customer)", err
      assert_includes File.read(File.join(dir, "sig/sigfactory/seal_job.rbs")), "def perform: (::Customer customer)"
      told = out.lines.grep(%r{\Atest/sealer_test}).map { _1[/:(\d+):/, 1].to_i }
      assert_equal [10, 11, 12], told, out
    end
  end
end
