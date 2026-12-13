module TaskPilot
  module Identity
    # Guards the canonical unique index against legacy rows that would make the
    # constraint unsafe. Reports counts only and never exposes addresses.
    module EmailUniqueness
      class Conflict < StandardError; end

      # Must stay equivalent to the canonical unique index in the users
      # migration; the identity schema spec compares them.
      CANONICAL_SQL = "lower(regexp_replace(email, '^[[:space:]]+|[[:space:]]+$', '', 'g'))"

      def self.verify!(connection, table: "users")
        return unless connection.table_exists?(table)

        blank, oversized, groups, rows = connection.select_rows(counts_sql(connection.quote_table_name(table))).first.map(&:to_i)
        return if [ blank, oversized, groups, rows ].all?(&:zero?)

        raise Conflict, "The #{table} table is not safe for the canonical email constraint: " \
                        "#{blank} blank, #{oversized} over the supported length, " \
                        "#{rows} duplicate rows across #{groups} canonical groups. " \
                        "Resolve these records without merging accounts or deleting data, then run the migration again."
      end

      def self.counts_sql(table)
        trimmed = "btrim(email)"
        <<~SQL
          SELECT
            (SELECT count(*) FROM #{table} WHERE email IS NULL OR #{trimmed} = ''),
            (SELECT count(*) FROM #{table} WHERE email IS NOT NULL AND char_length(#{trimmed}) > #{EmailAddress::MAX_LENGTH}),
            (SELECT count(*) FROM (
              SELECT 1 FROM #{table} WHERE email IS NOT NULL AND #{trimmed} <> ''
              GROUP BY #{CANONICAL_SQL} HAVING count(*) > 1
            ) affected_groups),
            (SELECT coalesce(sum(affected), 0) FROM (
              SELECT count(*) AS affected FROM #{table} WHERE email IS NOT NULL AND #{trimmed} <> ''
              GROUP BY #{CANONICAL_SQL} HAVING count(*) > 1
            ) affected_rows)
        SQL
      end

      private_class_method :counts_sql
    end
  end
end
