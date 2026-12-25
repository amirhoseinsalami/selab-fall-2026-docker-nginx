package ir.ac.sharif.selab.ci;

import ir.ac.sharif.selab.domain.AppUser;
import ir.ac.sharif.selab.domain.Course;
import ir.ac.sharif.selab.domain.CourseStatus;
import ir.ac.sharif.selab.domain.Role;
import ir.ac.sharif.selab.repository.AppUserRepository;
import ir.ac.sharif.selab.repository.CourseRepository;
import jakarta.persistence.EntityManager;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.transaction.annotation.Transactional;

import javax.sql.DataSource;
import java.sql.Connection;

import static org.assertj.core.api.Assertions.assertThat;

@SpringBootTest(properties = {
        "spring.datasource.url=${CI_POSTGRES_URL}",
        "spring.datasource.username=${CI_POSTGRES_USER}",
        "spring.datasource.password=${CI_POSTGRES_PASSWORD}",
        "spring.jpa.hibernate.ddl-auto=create-drop"
})
@Transactional
class PostgresCourseIntegrationTest {

    @Autowired private DataSource dataSource;
    @Autowired private AppUserRepository users;
    @Autowired private CourseRepository courses;
    @Autowired private EntityManager entityManager;

    @Test
    void writesAndReadsACourseFromRealPostgres() throws Exception {
        try (Connection connection = dataSource.getConnection()) {
            assertThat(connection.getMetaData().getDatabaseProductName()).isEqualTo("PostgreSQL");
        }
        AppUser instructor = users.findAll().stream()
                .filter(user -> user.getRole() == Role.INSTRUCTOR)
                .findFirst().orElseThrow();
        Course saved = courses.saveAndFlush(new Course("CI-IT-01", "Integration course", instructor));
        Long id = saved.getId();
        entityManager.clear(); // Do not read the entity from JPA's first-level cache.
        Course read = courses.findById(id).orElseThrow();
        assertThat(read.getCode()).isEqualTo("CI-IT-01");
        assertThat(read.getTitle()).isEqualTo("Integration course");
        assertThat(read.getStatus()).isEqualTo(CourseStatus.DRAFT);
        assertThat(read.getInstructor().getId()).isEqualTo(instructor.getId());
    }
}
