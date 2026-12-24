# frozen_string_literal: true

page = ->(body, more = {}, base: "ActionController::Base") { { "app/controllers/zpages_controller.rb" => "class ZpagesController < #{base}\n#{body}\n  def zval\n    run_callbacks(:process_action) { 1 }\n    @zdata\n  end\nend\n" }.merge(more) }
one = ->(name, body, more = {}, **o) { [name, page[body, more, **o], "ZpagesController"] }
[
  one["right code, a block", "  before_action { @zdata = Customer.new(name: \"a\") }\n  before_action { @ztotal = 0 }\n\n  def show = @zdata.name.to_s\n\n  def index = @ztotal + 1\n"],
  one["right code, a method", "  before_action :zload\n\n  def show = @zdata.name.to_s\n\n  def index = @ztotal + 1\n\n  private\n\n  def zload\n    @zdata = Customer.new(name: \"a\")\n    @ztotal = 0\n  end\n\n  public\n"],
  one["right code, block after block", "  before_action { @zdata = Customer.new(name: \"a\") }\n  before_action { @zlong = @zdata.name.to_s.size }\n  before_action { redirect_to \"/\" if @zdata.name.nil? }\n"],
  one["right code, a view", "  before_action { @zdata = Customer.new(name: \"a\") }\n  def show; end\n", { "app/views/zpages/show.html.erb" => "<%= @zdata.name.upcase %>\n" }],
  one["right code, a list", "  before_action { @zdata = [] }\n  before_action { @zrows = [1] }\n\n  def show = @zdata << \"a\"\n\n  def index = @zrows.map { _1 + 1 }\n"],
  one["a list grows in a def", "  before_action { @zdata = [1] }\n  before_action :zgrow\n  def zgrow = @zdata << \"s\"\n"],
  one["a list of a def grows in a block", "  before_action :zlist\n  before_action { @zdata << \"s\" }\n  def zlist = @zdata = [1]\n"],
  one["a list grows in a def, both in defs", "  before_action :zlist\n  before_action :zgrow\n  def zlist = @zdata = [1]\n  def zgrow = @zdata << \"s\"\n"],
  one["a hash that a block fills", "  before_action { @zdata = { \"a\" => 1 } }\n  before_action { @zdata[\"b\"] = \"s\" }\n"],
  one["a list pushed to by name", "  before_action { @zdata = [1] }\n  before_action { @zdata.push(\"s\") }\n"],
]
