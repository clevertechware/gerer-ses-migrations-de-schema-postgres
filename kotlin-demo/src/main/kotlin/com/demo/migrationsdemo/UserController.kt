package com.demo.migrationsdemo

import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.RestController

@RestController
class UserController(private val jdbcTemplate: JdbcTemplate) {

    @GetMapping("/healthz")
    fun health(): String = "ok"

    @GetMapping("/users")
    fun users(): List<User> =
        jdbcTemplate.query("SELECT id, name, validated, email FROM users ORDER BY id") { rs, _ ->
            User(
                id = rs.getInt("id"),
                name = rs.getString("name"),
                validated = rs.getBoolean("validated"),
                email = rs.getString("email"),
            )
        }
}
