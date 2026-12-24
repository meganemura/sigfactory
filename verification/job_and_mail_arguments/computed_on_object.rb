# A def on the class of a job that no text names, which hands on a computed name or a block. Run in an empty folder, as forms.rb.
require_relative "shop"
o = ->(d, use) { "#{LOW}kind = KeepJob.const_get(:PackJob)\n    class << kind\n      #{d}\n    end\n    #{use}" }
job("computed_name", wide: o["def widen(any) = public_send(any, \"wide\")", "kind.widen(:perform_later)"])
job("computed_text", wide: o["def widen(any) = send(\"perform_\#{any}\", \"wide\")", "kind.widen(:later)"])
job("handed_block", wide: o["def widen(&any) = instance_exec(&any)", "kind.widen { perform_later(\"wide\") }"])
job("exec_block", wide: "#{LOW}kind = KeepJob.const_get(:PackJob)\n    kind.instance_exec { perform_later(\"wide\") }")
job("no_object", wide: "#{LOW}kind = KeepJob.const_get(:PackJob)\n    any = [:perform_later].first\n    kind.public_send(any, \"wide\")")
job("computed_plain", wide: o["def weigh = 1", "kind.weigh"])
