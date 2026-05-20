package dev.juanchi.lab.springboot;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.WebMvcTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.context.annotation.Import;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@WebMvcTest(controllers = ShipmentController.class)
@Import({ShipmentService.class, InMemoryShipmentRepository.class})
@ActiveProfiles("test")
class ShipmentControllerTest {
  private final MockMvc mvc;

  @MockBean
  private OperationsRepository operationsRepository;

  @Autowired
  ShipmentControllerTest(MockMvc mvc) {
    this.mvc = mvc;
  }

  @Test
  void returnsShipmentByTrackingId() throws Exception {
    mvc.perform(get("/shipments/TRK-00000001"))
      .andExpect(status().isOk())
      .andExpect(jsonPath("$.trackingId").value("TRK-00000001"))
      .andExpect(jsonPath("$.status").value("IN_TRANSIT"));
  }
}
