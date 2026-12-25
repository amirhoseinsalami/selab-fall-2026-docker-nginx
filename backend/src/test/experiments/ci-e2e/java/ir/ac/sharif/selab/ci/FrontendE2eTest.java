package ir.ac.sharif.selab.ci;

import ir.ac.sharif.selab.domain.Course;
import ir.ac.sharif.selab.repository.CourseRepository;
import ir.ac.sharif.selab.web.ForbiddenException;
import ir.ac.sharif.selab.web.NotFoundException;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestComponent;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.context.annotation.Import;
import org.springframework.context.annotation.Profile;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

import javax.sql.DataSource;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.concurrent.TimeUnit;

import static org.assertj.core.api.Assertions.assertThat;

@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT, properties = {
        "spring.datasource.url=${CI_POSTGRES_URL}",
        "spring.datasource.username=${CI_POSTGRES_USER}",
        "spring.datasource.password=${CI_POSTGRES_PASSWORD}",
        "spring.jpa.hibernate.ddl-auto=create-drop",
        "server.address=127.0.0.1"
})
@ActiveProfiles("ci-e2e")
@Import(FrontendE2eTest.DeleteFixture.class)
class FrontendE2eTest {

    @LocalServerPort private int port;
    @Autowired private DataSource dataSource;

    @Test
    void runsPlaywrightAgainstRealApplicationAndPostgres() throws Exception {
        try (var connection = dataSource.getConnection()) {
            assertThat(connection.getMetaData().getDatabaseProductName()).isEqualTo("PostgreSQL");
        }
        Path log = Path.of("target", "playwright-e2e.log").toAbsolutePath();
        Files.createDirectories(log.getParent());
        ProcessBuilder builder = new ProcessBuilder("node", "node_modules/@playwright/test/cli.js",
                "test", "course.e2e.spec.mjs", "--reporter=line", "--workers=1",
                "--output=test-results");
        builder.directory(Path.of("..", "ci").toAbsolutePath().normalize().toFile());
        builder.environment().put("E2E_BASE_URL", "http://127.0.0.1:" + port);
        builder.redirectErrorStream(true).redirectOutput(log.toFile());
        Process process = builder.start();
        boolean finished = process.waitFor(120, TimeUnit.SECONDS);
        if (!finished) {
            process.destroyForcibly();
            process.waitFor();
        }
        System.out.println(Files.readString(log));
        assertThat(finished).as("Playwright completed before timeout").isTrue();
        assertThat(process.exitValue()).as("Playwright exit code").isZero();
    }

    // Test-classpath only. No deletion endpoint or UI is added to the released app.
    @RestController
    @TestComponent
    @Profile("ci-e2e")
    static class DeleteFixture {
        private final CourseRepository courses;

        DeleteFixture(CourseRepository courses) {
            this.courses = courses;
        }

        @GetMapping(value = "/ci-e2e/delete/{id}", produces = MediaType.TEXT_HTML_VALUE)
        String deletePage(@PathVariable("id") Long id) {
            return """
                    <!doctype html><html lang="en"><head><meta charset="utf-8"></head><body>
                    <h1>CI-only delete fixture</h1>
                    <button id="delete">Delete test course</button>
                    <p id="result" role="status"></p>
                    <script>
                      document.getElementById('delete').onclick = async () => {
                        const response = await fetch('/ci-e2e/courses/%d', {
                          method: 'DELETE',
                          headers: { 'X-Demo-User-Id': localStorage.getItem('selab.demoUserId') }
                        });
                        document.getElementById('result').textContent =
                          response.status === 204 ? 'Deleted' : 'Delete failed: ' + response.status;
                      };
                    </script></body></html>
                    """.formatted(id);
        }

        @DeleteMapping("/ci-e2e/courses/{id}")
        @ResponseStatus(HttpStatus.NO_CONTENT)
        @Transactional
        void delete(@PathVariable("id") Long id,
                    @RequestHeader("X-Demo-User-Id") Long userId) {
            Course course = courses.findById(id).orElseThrow(() -> new NotFoundException("Course not found"));
            if (!course.getCode().startsWith("CIE2E") || !course.getInstructor().getId().equals(userId)) {
                throw new ForbiddenException("Only the owner's CI-created test course can be deleted");
            }
            courses.delete(course);
            courses.flush();
        }
    }
}
