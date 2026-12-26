# frozen_string_literal: true

# Pass the root of the shop generated for bound_shop_cases.rb.
# The record interface can have other receivers. Its unsaved interface
# and the shared interface of a different concern keep their lists.
root = File.join(ARGV.fetch(0), "sig/sigfactory")
abort "missing Quoted on Order" unless File.read(File.join(root, "quoted.rbs")).include?("::Order::_Record")
order = File.read(File.join(root, "order.rbs"))
labelled = File.read(File.join(root, "labelled.rbs"))
abort "missing record interface" unless order.include?("interface ::Order::_Record")
abort "missing unsaved record list" unless order.include?("%a{implemented_by: ::Order}\ninterface ::Order::_Unsaved")
abort "missing shared list" unless labelled.include?("%a{implemented_by: ::Coupon, ::Customer}")
abort "HOLE: Alternate also runs quote_total" if order.include?("%a{implemented_by: ::Order}\ninterface ::Order::_Record")

puts "ok: both unrelated lists remain"
