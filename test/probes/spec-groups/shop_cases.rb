# What an example, a hook, or a let of RSpec passes to the app's own methods.
# The body of a group runs on the group's class and an example on an object of
# it, so `zname` there is the group's let. A block may still run on another
# object, and a nested group may answer the name with a value of its own.
# The values are what rspec-core 3.13 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.gg0(given) = [given]
      def self.gg1(given) = [given]
      def self.gg2(given) = [given]
      def self.gg3(given) = [given]
      def self.gh0(given) = [given]
      def self.gh5(given) = [given]
      def self.gh6(given) = [given]
      def self.gi0(given) = [given]
      def self.gi1(given) = [given]
      def self.gi3(given) = [given]
      def self.gi4(given) = [given]
      def self.gi5(given) = [given]
      def self.gi6(given) = [given]
      def self.gi7(given) = [given]

    RUBY
  ],
  "write" => {
    "spec/rails_helper.rb" => "require \"rspec/rails\"\n",
    "spec/models/probe_spec.rb" => <<~'RUBY'
      require "rails_helper"

      RSpec.describe "turned" do
        let(:zname) { "a" }
        it { Struct.new(:zname).new(1).instance_exec { Coupon.gh0(zname) } }
      end

      # gg0 to gg2: what a let gives, in a hook and in a nested group's example.
      RSpec.describe "right" do
        let(:zname) { "a" }
        before { Coupon.gg0(zname) }
        it { Coupon.gg1(zname) }

        context "nested" do
          it { Coupon.gg2(zname) }
        end
      end

      # A group whose block takes no note has no class.
      RSpec.describe("braces") { let(:zname) { 1 }; it { Coupon.gh5(zname) } }

      RSpec.describe "a group in a loop" do
        let(:zname) { "a" }
        [1].each do |given|
          context "each" do
            let(:zname) { given }
            it { Coupon.gh6(zname) }
          end
        end
      end

      # What a nested group answers in place of the outer one's, for a hook of the
      # outer group.
      RSpec.describe "outer let" do
        let(:zname) { "a" }
        before { Coupon.gi0(zname) }

        context "nested" do
          let(:zname) { 1 }
          it { true }
        end
      end

      RSpec.describe "outer def" do
        def zname = "a"
        before { Coupon.gi1(zname) }

        context "nested" do
          def zname = 1
          it { true }
        end
      end

      RSpec.shared_context "one" do
        let(:zname) { 1 }
      end

      RSpec.describe "outer context" do
        let(:zname) { "a" }
        before { Coupon.gi3(zname) }

        context "nested" do
          include_context "one"
          it { true }
        end
      end

      RSpec.shared_examples "handed" do
        it { Coupon.gi4(zname) }
      end

      RSpec.describe "shared" do
        let(:zname) { "a" }
        it_behaves_like "handed" do
          let(:zname) { 1 }
        end
      end

      RSpec.describe "kept" do
        let(:zname) { "a" }
        before { @kept = zname }
        it { Coupon.gg3(zname) }

        context "nested" do
          before { @kept = 1 }
          it { Coupon.gi5(@kept) }
        end
      end

      RSpec.describe "around" do
        let(:zname) { "a" }
        around do |example|
          kept = Coupon.gi6(zname)
          example.run if kept
        end

        context "nested" do
          let(:zname) { 1 }
          it { true }
        end
      end

      RSpec.describe "a local of the body" do
        given = "a"
        given = 1 if given
        it { Coupon.gi7(given) }
      end
    RUBY
  }
}.freeze
CASES = [
  ["right, gg0", nil, "[\"a\"]", "Coupon.gg0"],
  ["right, gg1", nil, "[\"a\"]", "Coupon.gg1"],
  ["right, gg2", nil, "[\"a\"]", "Coupon.gg2"],
  ["right, gg3", nil, "[\"a\"]", "Coupon.gg3"],
  ["gh0", nil, "[1]", "Coupon.gh0"],
  ["gh5", nil, "[1]", "Coupon.gh5"],
  ["gh6", nil, "[1]", "Coupon.gh6"],
  ["gi0", nil, "[1]", "Coupon.gi0"],
  ["gi1", nil, "[1]", "Coupon.gi1"],
  ["gi3", nil, "[1]", "Coupon.gi3"],
  ["gi4", nil, "[1]", "Coupon.gi4"],
  ["gi5", nil, "[1]", "Coupon.gi5"],
  ["gi6", nil, "[1]", "Coupon.gi6"],
  ["gi7", nil, "[1]", "Coupon.gi7"]
].freeze
