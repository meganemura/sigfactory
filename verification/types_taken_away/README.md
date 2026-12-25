# Ways around rules that take a type away

`shop_cases.rb` has a Shop for each form (`ONLY`): a method that a callback runs before the variable is written (`cb_*`), a page that code far from its controller renders (`page_*`, `mail_*`, `assigns_*`), and a query that something else answers (`query_*`). `../views_and_cycles/truth.rb` gives Ruby's values.

Read at a70a14139 with scarp. The controls `cb_right`, `page_right`, and `query_right` keep their types. Still wrong, as on main:

| Form | Why |
|---|---|
| `mail_default`, `mail_controller_path` | `default template_path:` and `def self.mailer_name` move a mailer's pages to another folder |
| `cb_production`, `cb_changed` | the booted chain of callbacks is the one of development, before any request |
| `cb_layout` | an earlier callback renders, and the method that names the layout runs before the later callbacks |
| `page_service_kept`, `mail_strings` | a renderer kept in an instance variable, and a folder's key built at run time |
| `assigns_protected` | `_protected_ivars` names the variable |
| `query_instantiate`, `query_connection` | what a relation is built from is replaced: `instantiate_instance_of`, `ActiveRecord::Result#cast_values` |
