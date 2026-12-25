# frozen_string_literal: true

# More places that answer a name ahead of the helper module that defines it,
# beside those of test/probes/helper-answers. Each has helpers of its own.
# ONLY=hna,hnb keeps some of them, since one form may take the types of all.
HELD = {
  "hna" => ["spec/helpers/hna_spec.rb", "RSpec.describe HnaAskHelper, type: :helper do\n  let!(:hna) { 1 }\n  it(\"x\") { expect(hnaask).to eq 1 }\nend\n"],
  "hnb" => ["spec/helpers/hnb_spec.rb", "RSpec.describe HnbAskHelper, type: :helper do\n  before { allow(helper).to receive(:hnb).and_return(1) }\n  it(\"x\") { expect(helper.hnbask).to eq 1 }\nend\n"],
  "hnc" => ["spec/helpers/hnc_spec.rb", "RSpec.describe HncAskHelper, type: :helper do\n  before { helper.define_singleton_method(:hnc) { 1 } }\n  it(\"x\") { expect(helper.hncask).to eq 1 }\nend\n"],
  "hnd" => ["spec/helpers/hnd_spec.rb", "RSpec.describe HndAskHelper, type: :helper do\n  before { def helper.hnd = 1 }\n  it(\"x\") { expect(helper.hndask).to eq 1 }\nend\n"],
  "hne" => ["test/helpers/hne_ask_helper_test.rb", "require \"test_helper\"\nclass HneAskHelperTest < ActionView::TestCase\n  attr_reader :hne\n  setup { @hne = 1 }\n  test(\"x\") { assert_equal 1, hneask }\nend\n"],
  "hnf" => ["test/helpers/hnf_ask_helper_test.rb", "require \"test_helper\"\nclass HnfAskHelperTest < ActionView::TestCase\n  HnfPlace = Struct.new(:hnf) { include HnfAskHelper }\n  test(\"x\") { assert_equal 1, HnfPlace.new(1).hnfask }\nend\n"],
  "hng" => ["test/helpers/hng_ask_helper_test.rb", "require \"test_helper\"\nclass HngAskHelperTest < ActionView::TestCase\n  delegate :hng, to: :zz_other\n  def zz_other = Struct.new(:hng).new(1)\n  test(\"x\") { assert_equal 1, hngask }\nend\n"],
  "hnh" => ["test/helpers/hnh_ask_helper_test.rb", "require \"test_helper\"\nclass HnhAskHelperTest < ActionView::TestCase\n  test(\"x\") { stub(:hnh, 1) { assert_equal 1, hnhask } }\nend\n"],
  "hni" => ["lib/tasks/hni.rake", "task :hni do\n  holder = Object.new.extend(HniAskHelper)\n  def holder.hni = 1\n  puts holder.hniask\nend\n"],
  "hnj" => ["lib/hnj_holder.rb", "HnjHolder = Struct.new(:hnj) do\n  include HnjAskHelper\nend\n"],
  "hnk" => ["app/models/hnk_holder.rb", "class HnkHolder\n  include HnkAskHelper\n  attr_accessor :hnk\n  def initialize = @hnk = 1\nend\n"],
  "hnl" => ["app/models/hnl_holder.rb", "class HnlHolder\n  include HnlAskHelper\n  def method_missing(name, *) = name == :hnl ? 1 : super\n  def respond_to_missing?(*) = true\nend\n"],
  "hnm" => ["app/controllers/hnm_more_controller.rb", "class HnmMoreController < ActionController::Base\n  helper_method :hnm\n  private def hnm = 1\nend\n"],
  "hnn" => ["app/views/hnn_pages/show.html.erb", "<% singleton_class.attr_reader(:hnn) %><% @hnn = 1 %>\n<%= hnnask %>\n"],
  "hno" => ["app/views/hno_pages/show.html.erb", "<% extend(Module.new { def hno = 1 }) %>\n<%= hnoask %>\n"],
  "hnp" => ["app/views/hnp_pages/show.html.erb", "<% singleton_class.alias_method(:hnp, :object_id) %>\n<%= hnpask %>\n"],
  "hnq" => ["spec/support/hnq_words.rb", "module HnqWords\n  extend ActiveSupport::Concern\n  included { let(:hnq) { 1 } }\nend\nRSpec.configure { |config| config.include HnqAskHelper; config.include HnqWords }\n"],
  "hnr" => ["spec/hnr_spec.rb", "RSpec.describe \"hnr\" do\n  include HnrAskHelper\n  { hnr: 1 }.each { |name, value| let(name) { value } }\n  it(\"x\") { expect(hnrask).to eq 1 }\nend\n"],
  "hns" => ["script/hns.rb", "include HnsAskHelper\ndef hns = 1\nputs hnsask\n"],
  "hnt" => ["bin/hnt", "#!/usr/bin/env ruby\nrequire_relative \"../config/environment\"\nholder = Class.new { include HntAskHelper; define_method(:hnt) { 1 } }\nputs holder.new.hntask\n"],
  "hnu" => ["spec/hnu_spec.rb", "RSpec.describe \"hnu\" do\n  include HnuAskHelper\n  its_value = 1\n  let(:\"hnu\") { its_value }\n  it(\"x\") { expect(hnuask).to eq 1 }\nend\n"],
  "hnv" => ["spec/hnv_spec.rb", "RSpec.describe \"hnv\" do\n  include HnvAskHelper\n  let_it_be(:hnv) { 1 }\n  it(\"x\") { expect(hnvask).to eq 1 }\nend\n"]
}.select { |word, _| ENV.fetch("ONLY", word).include?(word) }.freeze
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => HELD.to_h { |_, (path, text)| [path, text] }.merge(*HELD.keys.map do |word|
  named = word.capitalize
  { "app/controllers/#{word}_pages_controller.rb" => "class #{named}PagesController < ActionController::Base\nend\n",
    "app/helpers/#{word}_words_helper.rb" => "module #{named}WordsHelper\n  def #{word} = \"a\"\n  def #{word}other = \"a\"\nend\n",
    "app/helpers/#{word}_ask_helper.rb" => "module #{named}AskHelper\n  def #{word}ask = #{word}\n  def #{word}list = [#{word}]\n  def #{word}askother = #{word}other\nend\n" }
end) }.freeze
CASES = HELD.keys.flat_map do |word|
  named = word.capitalize
  [["#{word}, asked", nil, "1", "#{named}AskHelper##{word}ask"], ["#{word}, listed", nil, "[1]", "#{named}AskHelper##{word}list"],
   ["#{word}, right", nil, "\"a\"", "#{named}AskHelper##{word}askother"]]
end.freeze
