if Order.count.zero?
  c = Customer.create!(name: "a"); o = Order.create!(customer: c); o.line_items.create!(sku: "a", unit_price: 3)
end
