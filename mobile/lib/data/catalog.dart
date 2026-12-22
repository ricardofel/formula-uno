import '../domain/models.dart';

/// Datos iniciales, para poder jugar sin haberse conectado nunca. Deben coincidir
/// con backend/migrations/0002_catalog.sql.
const initialDrivers = [
  Driver('drv-01', 'Leo Marín', 'Escudería Cóndor'),
  Driver('drv-02', 'Ada Kovic', 'Escudería Cóndor'),
  Driver('drv-03', 'Bruno Salvat', 'Boreal Racing'),
  Driver('drv-04', 'Inés Quiroga', 'Boreal Racing'),
  Driver('drv-05', 'Tomás Rehn', 'Volcán GP'),
  Driver('drv-06', 'Mila Estévez', 'Volcán GP'),
  Driver('drv-07', 'Hugo Lindqvist', 'Náutica Motorsport'),
  Driver('drv-08', 'Sara Okonedo', 'Náutica Motorsport'),
  Driver('drv-09', 'Iker Dávalos', 'Quasar Racing'),
  Driver('drv-10', 'Noa Ferretti', 'Quasar Racing'),
  Driver('drv-11', 'Dario Whitlock', 'Halcón Competición'),
  Driver('drv-12', 'Vera Montalbán', 'Halcón Competición'),
];

const initialTracks = [
  Track('trk-costa', 'Circuito Costa Azulada'),
  Track('trk-sierra', 'Autódromo Sierra Alta'),
  Track('trk-puerto', 'Urbano de Puerto Niebla'),
];
