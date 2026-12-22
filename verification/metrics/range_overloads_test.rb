# frozen_string_literal: true

require_relative "range_overloads"
require "open3"
require "tempfile"

def alt(signature)
  RangeOverloads.alternative(RBS::Parser.parse_method_type(signature))
end

def check(alts, expected, count = 1)
  Tempfile.create do |file|
    file.write(JSON.generate(alts: alts, count: count, target: "::Time"))
    file.flush
    out, status = Open3.capture2e("bin/lean-run", "verification/lean/RangeOverloads.lean",
                                 file.path, chdir: File.expand_path("../..", __dir__))
    raise out unless status.success? == expected && out.include?(expected ? "results agree" : "rejected overloads")
  end
end

integer = alt("(::Integer) -> ::Time")
numeric = alt("(::Numeric) -> ::Time")
conflict = alt("(::Numeric) -> ::String")
check([integer, numeric], true)
check([integer, conflict], false)
check([conflict, integer], false)
check([integer, alt("(::Integer, ::Integer) -> ::String")], true)
check([alt("(::String) -> ::Time")], false)
check([], false)
utc = RangeOverloads.core("::Time", "utc")
check(utc, true, 6)
check(utc, false, 8)
