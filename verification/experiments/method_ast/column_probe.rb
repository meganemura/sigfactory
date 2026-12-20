# frozen_string_literal: true

# Run only via the prepared test app's Rails runner. No application rows needed.
raise "test database required" unless Rails.env.test?
ActiveRecord::Base.connection_pool.with_connection do |db|
  db.transaction do
    db.execute("SET TRANSACTION READ ONLY")
    samples = {}
    [[User, "github"], [DocMethod, "path"]].each do |model, field|
      table = model.table_name
      row = db.select_one(<<~SQL)
        SELECT typname, attnotnull FROM pg_attribute
        JOIN pg_type ON pg_type.oid = atttypid
        WHERE attrelid = #{db.quote(table)}::regclass AND attname = #{db.quote(field)}
          AND attnum > 0 AND NOT attisdropped
      SQL
      raise "column drift" unless row == { "typname" => "varchar", "attnotnull" => false }
      raise "custom type" unless model.type_for_attribute(field).type == :string
      samples[model] = [nil, "", "a/b", "資料"].map do |value|
        record = model.find_by_sql("SELECT #{db.quote(value)}::varchar AS #{db.quote_column_name(field)}").fetch(0)
        actual = record.public_send(field)
        raise "reader mismatch" unless actual == value && (actual.nil? || actual.is_a?(String))
        record
      end
      relation = model.unscoped.from(
        "(VALUES (2, 'a'::varchar), (3, NULL::varchar)) AS #{db.quote_table_name(table)}(id, #{db.quote_column_name(field)})"
      ).select(:id, field)
      raise "wrong projection" unless relation.where(id: 2).first!.public_send(field) == "a"
      raise "lost null" unless relation.where(id: 3).first!.public_send(field).nil?
      begin
        relation.where(id: 4).first!
        raise "missing row returned"
      rescue ActiveRecord::RecordNotFound
        # A missing row interrupts the prefix.
      end
      puts "checked #{table}.#{field} nullable varchar and four reader cases"
    end
    pairs = (samples.fetch(User) + [nil]).product(samples.fetch(DocMethod))
    pairs.each do |user, doc|
      username = user.present? ? user.github : "<your name>"
      branch = GitBranchnameGenerator.new(username: username, doc_path: doc.path).branchname
      raise "unexpected branch type" unless branch.is_a?(String)
    end
    puts "checked #{pairs.length} model-to-generator combinations"
  end
end
