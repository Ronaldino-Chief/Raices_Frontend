import 'raices_data.dart';

const sanLorenzoImage =
    'https://upload.wikimedia.org/wikipedia/commons/4/4d/Plaza_principal_de_San_Lorenzo_%282024%29_-_M%C3%A9ndez%2C_Bolivia.jpg';
const sanLorenzoImageCredit =
    'Foto: Ruditaly, Wikimedia Commons, CC BY-SA 4.0. '
    'https://commons.wikimedia.org/wiki/File:Plaza_principal_de_San_Lorenzo_(2024)_-_M%C3%A9ndez,_Bolivia.jpg '
    'https://creativecommons.org/licenses/by-sa/4.0/';

Place enrichSanLorenzoPlace(Place place) {
  final (description, image, credit) = switch (place.name) {
    'Casa Museo Moto Méndez' => (
      'La casa de Eustaquio «Moto» Méndez, figura de la independencia de Tarija, es hoy un museo dedicado a su legado. Fuente: Universidad Autónoma Juan Misael Saracho, https://www.uajms.edu.bo/extension-universitaria/cultura-y-deportes/la-casa-del-coronel-eustaquio-mendez-el-moto/',
      'https://upload.wikimedia.org/wikipedia/commons/1/1e/Casa_de_Eustaquio_M%C3%A9ndez_de_dia.jpg',
      'Foto: Kusillo47, Wikimedia Commons, CC BY-SA 4.0. https://commons.wikimedia.org/wiki/File:Casa_de_Eustaquio_M%C3%A9ndez_de_dia.jpg https://creativecommons.org/licenses/by-sa/4.0/',
    ),
    'Plaza principal de San Lorenzo' => (
      'La plaza principal y la iglesia forman parte del recorrido por el centro histórico de San Lorenzo. Fuente: Universidad Autónoma Juan Misael Saracho, https://biblioteca.uajms.edu.bo/biblioteca/opac_css/doc_num.php?explnum_id=23430',
      sanLorenzoImage,
      sanLorenzoImageCredit,
    ),
    'Iglesia de San Lorenzo' => (
      'La iglesia histórica de San Lorenzo forma parte del patrimonio arquitectónico de la localidad. El Gobierno Municipal de Tarija sitúa su construcción original en 1709. Fuente: https://www.tarija.bo/tarija/conozcamos-tarija/',
      'https://upload.wikimedia.org/wikipedia/commons/1/15/Iglesia_de_San_Lorenzo_-_Tarija..jpg',
      'Foto: Evel, Wikimedia Commons, CC BY-SA 3.0. https://commons.wikimedia.org/wiki/File:Iglesia_de_San_Lorenzo_-_Tarija..jpg https://creativecommons.org/licenses/by-sa/3.0/',
    ),
    _ => (null, null, null),
  };
  if (description == null) return place;
  final (latitude, longitude) = switch (place.name) {
    'Casa Museo Moto Méndez' => (-21.417436, -64.749684),
    'Plaza principal de San Lorenzo' => (-21.41792, -64.74936),
    'Iglesia de San Lorenzo' => (-21.418687, -64.749545),
    _ => (null, null),
  };
  return Place(
    place.id,
    place.name,
    description,
    place.minutes,
    imageUrl: place.imageUrl == null || place.imageUrl!.isEmpty
        ? image
        : place.imageUrl,
    points: place.points,
    category: place.category,
    latitude: place.latitude ?? latitude,
    longitude: place.longitude ?? longitude,
    credit: place.imageUrl == null || place.imageUrl!.isEmpty ? credit : null,
  );
}
