# Right uses of a query with chosen columns: each line runs, so a check that refuses one that main takes is a false finding.
class PackUses
  STATUS = %i[status note].freeze

  def run
    [
      Order.where(id: Order.select(:id)).count,
      Order.where.not(id: Order.select(:id)).count,
      Order.where(customer: Customer.select(:id)).count,
      Order.where(customer_id: Customer.select(:id)).count,
      Order.where(id: Order.where(status: "paid").select(:id)).or(Order.where(id: 1)).count,
      Order.select(:id, *STATUS).to_a.size,
      Order.select(:id, "status").to_a.size,
      Order.select(:id, :status).map(&:status).size,
      Order.select(:id, :status).each_with_index.map { |one, at| [one.id, at] }.size,
      Order.select(:id, :customer_id).includes(:customer).map { |one| one.customer.name }.size,
      Order.select(:id, :status).as_json.size,
      Order.select(:id).select("count(*) AS many").group(:id).map { |one| one.many }.size,
      Order.select(:id).select { |one| one.id }.size,
      Order.select(:id, :status).index_by(&:id).size,
      Order.select(:id, :status).group_by(&:status).size,
      Order.select(:id).find_each.map(&:id).size,
      Order.select(:id).joins(:line_items).distinct.to_a.size,
      Order.select(:id, :customer_id).order(:id).first&.customer&.name.to_s.size,
      Customer.first!.orders.select(:id, :note).map { |one| one.note.to_s }.size,
      Customer.where(id: Order.select(:customer_id)).size,
      Order.with(paid: Order.select(:id)).to_a.size,
      Order.select(:id, :remark).map(&:remark).size,
      Order.exists?(id: Order.select(:id)) ? 1 : 0,
      Order.select(:id).to_sql.size,
      Order.select(:id).merge(Order.where(status: "paid")).to_a.size,
      (Order.select(:id, :note) + Order.select(:id, :note)).size,
      Order.select(:id, :note).order(note: :asc).limit(2).offset(0).to_a.size,
      Order.select(:id, :placed_at).find_by(status: "paid")&.placed_at.to_s.size,
      Order.select(:id).pluck(:note).size,
      Order.select(:id, :gift_wrap).to_sql.size
    ]
  end
end
