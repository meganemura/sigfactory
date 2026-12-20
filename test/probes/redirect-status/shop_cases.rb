# Action Pack's redirect_to ends with `self.status = proposed_status`, and
# the status is what Rack::Utils.status_code gives: an Integer for a symbol
# it knows, and `status.to_i` for any other value. A value whose own to_i
# gives something else is what redirect_to returns. Each value is what a
# run of Action Pack 8.1 showed. R3, R4, and R7 are the controls.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/odd_status.rb" => "class OddStatus\n  def to_i = \"x\"\nend\n",
    "app/controllers/redirect_probes_controller.rb" => <<~RUBY,
      class RedirectProbesController < ActionController::Base
        def r1 = redirect_to("/", status: OddStatus.new)
        def r2 = redirect_to({ action: :r3, status: OddStatus.new })
        def r3 = redirect_to("/", status: 301)
        def r4 = redirect_to("/")
        def r5 = redirect_back_or_to("/", status: OddStatus.new)
        def r6 = redirect_to("/", **odd_options)
        def r7 = redirect_to("/", status: :see_other, notice: "Saved")
        def r8 = redirect_to(odd_location)
        def odd_options = { status: OddStatus.new }
        def odd_location = { action: :r3, status: OddStatus.new }
      end
    RUBY
    "sig/redirect_probes.rbs" => "class RedirectProbesController\n  def odd_options: () -> Hash[Symbol, untyped]\n  def odd_location: () -> Hash[Symbol, untyped]\nend\n"
  }
}.freeze
CASES = [
  ["R1 a status whose to_i gives a String", nil, '"x"', "RedirectProbesController#r1"],
  ["R2 the status in the options hash", nil, '"x"', "RedirectProbesController#r2"],
  ["R3 an Integer status", nil, "301", "RedirectProbesController#r3"],
  ["R4 no status", nil, "302", "RedirectProbesController#r4"],
  ["R5 redirect_back_or_to passes the status on", nil, '"x"', "RedirectProbesController#r5"],
  ["R6 a status in a splatted hash", nil, '"x"', "RedirectProbesController#r6"],
  ["R7 a Symbol status beside a flash key", nil, "303", "RedirectProbesController#r7"],
  ["R8 a hash of options the signature types", nil, '"x"', "RedirectProbesController#r8"]
].freeze
