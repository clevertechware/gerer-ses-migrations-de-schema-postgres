package com.demo.migrationsdemo

import org.springframework.boot.autoconfigure.SpringBootApplication
import org.springframework.boot.runApplication

@SpringBootApplication
class MigrationsDemoApplication

fun main(args: Array<String>) {
    runApplication<MigrationsDemoApplication>(*args)
}
