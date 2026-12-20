This repository was created for the project _FPGA-baseret detektion af fejl i børstede DC-motorer_ (_FPGA-based detection of errors in brushed DC motors_).
The project is a 3rd semester-project for electrical engineering studies at Aalborg University in Denmark,
and it was thus created by students @dintil (https://www.github.com/dintil), @JacobHansen02 (https://www.github.com/JacobHansen02), @LuccaDKjaergaard (https://www.github.com/LuccaDKjaergaard), and @rallerullepoelse (https://www.github.com/rallerullepoelse)
in the Fall semester of 2026.

The files included are:

* _P3_ folder: A Vivado project containing VHDL-code to read an analog signal from a brushed DC-motor on an FPGA's built-in ADC at ~40kHz, calculate selected statistical parameters on the sampled signal, determine whether the motor has a fault (and in some cases, which fault it is), and communicate the findings on an OLED-screen and through UART.
* _UART_script.py_: A Python-script to parse the FPGA's UART-transmission.
* _tests_ folder: Contains documentation of 2 of the tests performed during the project.
