# frozen_string_literal: true

require "json"
require "nokogiri"

# Call after test boot with a trusted time attribute and formatter.
module OptionCast
  def self.observe(model, attribute, options, helper, forms: nil)
    raise unless model.type_for_attribute(attribute.to_s).type == :time
    render = lambda do |pairs, selection|
      html = helper.options_for_select(pairs, selection)
      forms&.write(%(<form><select name="chosen">#{html}</select></form>))
      Nokogiri::HTML.fragment(html).css("option[selected]").map { |o| o["value"] }
    end
    cast = lambda do |value|
      record = model.new
      record.public_send(:"#{attribute}=", value)
      yield(record.public_send(attribute))
    end
    sql = lambda do |value|
      model.with_connection do |db|
        type = model.type_for_attribute(attribute.to_s)
        bind = ActiveRecord::Relation::QueryAttribute.new(attribute.to_s, type.cast(value), type)
        db.exec_query("SELECT ($1::time)::text", "OptionCast", [bind]).rows.fetch(0).fetch(0)
      end
    end
    before, after = options
    raise if before.empty? || before.size != after.size
    before.zip(after).map do |old, new_row|
      left = old.last
      right = new_row.last
      selected = cast.call(left)
      { oldLabel: old.first, newLabel: new_row.first, oldValue: left, newValue: right,
        oldSelected: render.call(before, selected), newSelected: render.call(after, selected),
        oldCast: selected, newCast: cast.call(right), oldSql: sql.call(left), newSql: sql.call(right) }
    end
  end
end
