# Project#untyped_members? checks only ::Array and ::Hash whose last type
# argument is untyped. Splatted Record ({ status: untyped }), Tuple ([untyped]),
# and Union (Hash[Symbol, untyped] | Hash[Symbol, Integer]) values bypass it
# and fit the ::Integer overload of redirect_to / redirect_back_or_to even
# when run time passes an object whose to_i returns "x". S0 is the control.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/odd_status2.rb" => "class OddStatus2\n  def to_i = \"x\"\nend\n",
    "app/controllers/redirect_splat_probes_controller.rb" => <<~RUBY,
      class RedirectSplatProbesController < ActionController::Base
        def s0 = redirect_to("/")
        def s1 = redirect_to("/", **odd_record)
        def s2 = redirect_back_or_to("/", **odd_record)
        def s3 = redirect_to(*odd_tuple)
        def s4 = redirect_to("/", **odd_union_hash)
        def odd_record = { status: OddStatus2.new }
        def odd_tuple = [{ action: :s0, status: OddStatus2.new }]
        def odd_union_hash = { status: OddStatus2.new }
      end
    RUBY
    "sig/redirect_splat_probes.rbs" => <<~RBS
      class RedirectSplatProbesController
        def odd_record: () -> { status: untyped }
        def odd_tuple: () -> [untyped]
        def odd_union_hash: () -> (Hash[Symbol, untyped] | Hash[Symbol, Integer])
      end
    RBS
  }
}.freeze
CASES = [
  ["S0 control no status", nil, "302", "RedirectSplatProbesController#s0"],
  ["S1 kwsplat record with untyped status", nil, '"x"', "RedirectSplatProbesController#s1"],
  ["S2 redirect_back_or_to kwsplat record with untyped status", nil, '"x"', "RedirectSplatProbesController#s2"],
  ["S3 splat tuple with untyped element", nil, '"x"', "RedirectSplatProbesController#s3"],
  ["S4 kwsplat union hash with untyped", nil, '"x"', "RedirectSplatProbesController#s4"]
].freeze
