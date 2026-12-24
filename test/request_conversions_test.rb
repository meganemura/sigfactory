# frozen_string_literal: true

require "test_helper"
require "tmpdir"

class RequestConversionsTest < Minitest::Test
  C = Sigfactory::RequestConversions

  # The text of the rounds, where each conversion in it holds.
  def read(text) = C.written(text, C.of(text).to_set { [_1.name, _1.key] })

  def test_a_conversion_reads_as_a_method_with_a_type
    { "params[:page].to_i + 1" => "params.ri_(:page)  + 1", "params[\"q\"].to_s.strip" => "params.rs_(\"q\") .strip",
      "params[:lat]&.to_f" => "params.nf_(:lat)  ", "[params[:a].to_s, \"é\", params[:b]&.to_i]" => "[params.rs_(:a) , \"é\", params.ni_(:b)  ]" }.each do |text, rounds|
      assert_equal rounds, read(text)
      assert_equal text.bytesize, rounds.bytesize
      assert_equal text, C.unwritten(rounds)
    end
  end

  def test_no_other_call_does
    ["params[:page]", "params[:page].to_sym", "params[key].to_i", "params[1].to_i", "params[:a][:b].to_i", "params[:page].to_s(2)", "params[:page]\n  .to_i",
     "order[:page].to_i", "self.params[:page].to_i", "params.to_s", "(params[:page]).to_i", "params[ :page ].to_i", "params[\"a)\"].to_i",
     "def params = { page: 1 }\nparams[:page].to_i", "attr_reader :params\nparams[:page].to_i", "params[:page].to_i ("].each { assert_equal _1, read(_1) }
  end

  def test_only_the_keys_and_the_conversions_that_hold
    text = "[params[:a].to_i, params[:b].to_i, params[:a].to_s]"
    assert_equal "[params.ri_(:a) , params[:b].to_i, params[:a].to_s]", C.written(text, Set[[:to_i, "a"]])
    assert_equal text, C.written(text, Set.new)
  end

  def test_the_stand_ins_fit
    C::GIVES.each_key { |name| assert_operator C::STAND_INS.fetch(name).length, :<=, name.length }
    assert_equal 6, [*C::STAND_INS.values, *C::OR_NIL.values].uniq.size
  end

  CONTROLLER = <<~RUBY
    class PagesController < ActionController::Base
      def index
        @page = params[:page].to_i
        @words = params[:q].to_s
        @near = params[:near]&.to_f
        @kind = params[:kind].to_s
      end

      private

      def words = params[:q].to_s
      def kind = params[:kind].to_s
      def named = params[:name]
    end
  RUBY

  # The key kind takes a value of the app's own ahead of an action.
  WRITES = <<~RUBY
    class KindsController < ActionController::Base
      before_action { params[:kind] = OpenStruct.new(to_s: 1) }
    end
  RUBY

  def test_the_conversion_types_what_holds_it_and_the_value_stays_untyped
    typed = types("app/controllers/pages_controller.rb" => CONTROLLER, "app/controllers/kinds_controller.rb" => WRITES)
    assert_equal({ "@page" => "::Integer", "@words" => "::String", "@near" => "::Float | nil",
                   "words" => "() ?{ (?) -> untyped } -> ::String", "kind" => "() ?{ (?) -> untyped } -> untyped", "named" => "() ?{ (?) -> untyped } -> untyped" }, typed)
  end

  def test_a_string_of_the_apps_own_takes_the_types_away
    typed = types("app/controllers/pages_controller.rb" => CONTROLLER, "config/initializers/words.rb" => "class String\n  def to_i(base = 10) = Integer(self, base, exception: false) || 0\nend\n")
    assert_equal [nil, "::String"], typed.values_at("@page", "@words")
  end

  # Array has no to_i, so a method_missing of the app's answers it, and the
  # text of a Parameters is the one of its hash.
  def test_a_method_that_answers_in_place_of_a_conversion_takes_the_types_away
    typed = types("app/controllers/pages_controller.rb" => CONTROLLER, "config/initializers/hashes.rb" => "class Hash\n  def to_s = nil\nend\n")
    assert_equal ["::Integer", nil], typed.values_at("@page", "@words")
    typed = types("app/controllers/pages_controller.rb" => CONTROLLER, "config/initializers/lists.rb" => "class Array\n  def method_missing(name, ...) = nil\nend\n")
    assert_equal [nil, nil], typed.values_at("@page", "@words")
  end

  private

  def types(files)
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      files.each { |path, text| Probe.write(dir, path, text) }
      files.each { |path, text| Probe.write(dir, path, text) }
      application = File.join(dir, "config/application.rb")
      File.write(application, File.read(application).sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\""))
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      status, _out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      signature = File.read(File.join(dir, "sig/sigfactory/pages_controller.rbs"))
      signature.scan(/^ +(@\w+): (.+)$/).to_h.merge(signature.scan(/def (words|kind|named): (.+)$/).to_h)
    end
  end
end
