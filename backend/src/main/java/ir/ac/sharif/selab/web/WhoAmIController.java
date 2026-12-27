
package ir.ac.sharif.selab.web;

import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.server.ResponseStatusException;

import java.net.InetAddress;
import java.util.Map;

@RestController
@RequestMapping("/api")
public class WhoAmIController {

    @GetMapping("/whoami")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Object> whoami(
            @RequestParam(defaultValue = "0") long delayMs) {

        if (delayMs < 0 || delayMs > 10000) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "delayMs must be between 0 and 10000"
            );
        }

        String instanceId = System.getenv("HOSTNAME");

        if (instanceId == null || instanceId.isBlank()) {
            try {
                instanceId = InetAddress.getLocalHost().getHostName();
            } catch (Exception e) {
                instanceId = "unknown";
            }
        }

        if (delayMs > 0) {
            try {
                Thread.sleep(delayMs);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                throw new ResponseStatusException(
                        HttpStatus.INTERNAL_SERVER_ERROR,
                        "Request interrupted"
                );
            }
        }

        return Map.of(
                "instanceId", instanceId,
                "version", System.getenv().getOrDefault("APP_VERSION", "local"),
                "delayMs", delayMs
        );
    }
}
