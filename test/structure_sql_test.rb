# frozen_string_literal: true

# What sigfactory reads from the SQL that pg_dump writes.
# verification/readers/schema_file/compare.rb holds it to a real database.

require_relative "test_helper"
require "sigfactory/booted/structure_sql"

class StructureSqlTest < Minitest::Test
  def test_a_table_with_what_later_statements_add
    structure = read(<<~SQL)
      SET client_encoding = 'UTF8';
      SELECT pg_catalog.set_config('search_path', '', false);
      CREATE TABLE public.orders (
          id bigint NOT NULL,
          "Note, or (more" text DEFAULT 'it''s; NOT NULL, (x'::text,
          total numeric(8,2) DEFAULT 0.0 NOT NULL,
          loud text GENERATED ALWAYS AS (upper("Note, or (more")) STORED,
          customer_id bigint,
          CONSTRAINT positive CHECK ((total > (0)::numeric))
      );
      ALTER TABLE ONLY public.orders ALTER COLUMN id SET DEFAULT nextval('public.orders_id_seq'::regclass);
      ALTER TABLE ONLY public.orders
          ADD CONSTRAINT orders_pkey PRIMARY KEY (id);
      ALTER TABLE ONLY public.orders
          ADD CONSTRAINT fk FOREIGN KEY (customer_id) REFERENCES public.customers(id) NOT VALID;
    SQL
    orders = structure.tables.fetch("orders")
    assert_equal [["id", "bigint", false, "nextval('public.orders_id_seq'::regclass)"], ["Note, or (more", "text", true, "'it''s; NOT NULL, (x'::text"],
                  ["total", "numeric(8,2)", false, "0.0"], ["loud", "text", true, nil], ["customer_id", "bigint", true, nil]],
                 orders.columns.map { [_1.name, _1.type, _1.null, _1.default] }
    assert_equal 'upper("Note, or (more")', orders.columns.fetch(3).generated
    assert_equal ["id"], orders.keys
    assert_equal [[["customer_id"], "customers", ["id"], false, false]], orders.foreign_keys.map { _1.to_h.values }
  end

  # The body of a function is text, whatever it holds.
  def test_a_function_defines_no_table
    structure = read(<<~SQL)
      \\restrict abc
      CREATE FUNCTION public.f() RETURNS trigger LANGUAGE plpgsql AS $_$
      BEGIN
        -- it's here; CREATE TABLE a (id bigint);
        EXECUTE 'CREATE TABLE b (id bigint);';
      END; $_$;
      CREATE TABLE audit.logs (id bigint);
      \\unrestrict abc
    SQL
    assert_equal ["audit.logs"], structure.tables.keys
  end

  def test_what_the_text_does_not_settle
    structure = read(<<~SQL)
      CREATE VIEW public.reports AS SELECT 1 AS id;
      CREATE TABLE public.child (extra text) INHERITS (public.parent);
      CREATE TABLE public.part PARTITION OF public.whole FOR VALUES IN (1);
      CREATE TABLE public.odd (id bigint SPARSE NOT NULL, note text WITH OPTIONS);
      CREATE TABLE public.dropped (id bigint);
      ALTER TABLE public.dropped DROP COLUMN id;
    SQL
    assert_equal %w[child dropped part reports], structure.unsettled.keys.sort
    # A type of words that no map of types holds is refused by its reader.
    assert_equal ["bigint SPARSE", "text WITH OPTIONS"], structure.tables.fetch("odd").columns.map(&:type)
  end

  def test_a_statement_that_may_do_anything_is_refused
    error = assert_raises(Sigfactory::StructureSql::Unknown) { read("CREATE TABLE a (id bigint);\nDO $$ BEGIN EXECUTE 'x'; END $$;") }
    assert_includes error.message, "DO $$"
  end

  private

  def read(text) = Sigfactory::StructureSql.new(text)
end
