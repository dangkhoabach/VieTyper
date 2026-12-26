/// Invented text for the detector tests. None of it comes from a real document.
enum DetectorSamples {
    /// An office notice, with a heading in capitals, names and figures.
    static let notice = """
        CỘNG HOÀ XÃ HỘI CHỦ NGHĨA VIỆT NAM
        Độc lập - Tự do - Hạnh phúc
        THÔNG BÁO
        Về việc tổ chức hội nghị tổng kết năm và triển khai kế hoạch quý tới
        Kính gửi: Trưởng các phòng, ban và toàn thể cán bộ, nhân viên trong công ty.
        Căn cứ kế hoạch công tác đã được ban giám đốc phê duyệt, công ty tổ chức hội nghị tổng kết vào lúc 8 giờ 30 sáng thứ Sáu tại hội trường tầng 3.
        Thành phần tham dự gồm ban giám đốc, trưởng phó các phòng và đại diện từng tổ sản xuất.
        Mỗi phòng chuẩn bị một bản báo cáo ngắn, nêu rõ kết quả đạt được, những khó khăn còn tồn tại và đề xuất cho giai đoạn tiếp theo.
        Phòng Hành chính chịu trách nhiệm chuẩn bị hội trường, máy chiếu, nước uống và tài liệu cho đại biểu.
        Phòng Kế toán gửi bảng tổng hợp doanh thu, chi phí và công nợ trước ngày 15 để kịp in ấn.
        Ông Trần Văn Hùng, phó giám đốc, phụ trách nội dung chương trình; bà Lê Thị Mai, trưởng phòng Nhân sự, phụ trách khen thưởng.
        Đề nghị các phòng, ban sắp xếp công việc, cử người tham dự đầy đủ và đúng giờ.
        Mọi thắc mắc xin liên hệ chị Phạm Thuý Hằng, số máy lẻ 214, trong giờ làm việc.
        Nơi nhận: như trên; lưu văn thư.
        TP. Hồ Chí Minh, ngày 12 tháng 3
        GIÁM ĐỐC
        NGUYỄN QUỐC KHÁNH
        """

    /// A letter between friends, in everyday words.
    static let letter = """
        Hà Nội, một chiều cuối thu
        Thảo thân mến,
        Lâu rồi mình chưa viết cho bạn một lá thư dài như thế này. Ở đây trời đã trở lạnh, sáng nào mở cửa cũng thấy sương giăng kín mặt hồ.
        Tuần trước mình về quê thăm bà. Bà vẫn khoẻ, vẫn dậy từ lúc gà gáy để quét sân và nhóm bếp. Khu vườn sau nhà năm nay sai quả lắm: bưởi, hồng xiêm, ổi, cả mấy cây khế ngọt bà trồng từ hồi mình còn bé xíu.
        Bà hỏi thăm bạn mãi, bảo bao giờ rảnh thì rủ nhau về chơi, bà sẽ nấu chè đỗ đen và gói bánh chưng cho mà ăn.
        Công việc của mình dạo này bận hơn trước. Sếp giao thêm một dự án mới, phải đi lại giữa hai chi nhánh suốt, có hôm tối mịt mới về tới nhà.
        Nhưng mình vẫn cố giữ thói quen đọc sách trước khi ngủ, mỗi tối vài chục trang, coi như phần thưởng cho một ngày dài.
        Còn bạn thì sao? Thằng cu Bin đã đi mẫu giáo chưa? Nghe nói nó nghịch lắm mà cũng tình cảm lắm, giống hệt bố nó ngày xưa.
        Hẹn bạn dịp nghỉ lễ sắp tới nhé. Mình sẽ mang cho bạn ít cốm làng Vòng và hộp ô mai mà bạn thích.
        Thương bạn nhiều,
        Quyên
        """

    /// English with the signs that are letters in TCVN3.
    static let englishWithSigns = """
        © 2026 Example Trading Ltd. All rights reserved.
        Copyright © the authors; reproduced with permission.
        Size: 30 × 40 cm, weight 1.2 kg
        The room is 4 × 5 m and has two windows.
        Add ½ cup of sugar and ¼ teaspoon of salt.
        Mix ¾ of the flour with the butter first.
        Use a 5 µm filter for the final pass.
        The beam is 250 µm wide at the focus.
        Price: £25 for adults, £12 for children.
        The total was ¥4,800 including tax.
        Divide 144 ÷ 12 to get the answer.
        Temperature: 20 °C ± 2 °C during the test.
        See § 12 of the agreement for details.
        Registered® and Trademark™ names belong to their owners.
        The brand name® must appear on every label.
        Tolerance is ±0.05 mm on all surfaces.
        Water boils at 100 °C at sea level.
        The report says «not for release» on every page.
        Interest is 4½ % a year, paid monthly.
        Rotate the part 90° and repeat the cut.
        Section ¶ 4 was removed in the second draft.
        The café opens at 7 and the crêpes are worth the wait.
        She sent her résumé to three companies last week.
        A naïve approach would sort the whole list first.
        The fiancée of the author wrote the foreword.
        Our façade was repainted in pale blue this spring.
        He ordered a piña colada and a jalapeño burger.
        The El Niño year brought heavy rain to the coast.
        The über-fast train covers the distance in an hour.
        They met at a soirée given by the embassy.
        The exposé appeared in the Sunday paper.
        Déjà vu is a strange feeling, most people agree.
        Cost: €15 per seat · groups of 10 pay €120.
        Speed 60 km/h · range 400 km · charge time 35 min
        Version 2.0 — released in March — fixes the crash.
        “Quoted text” with ‘curly’ marks and an ellipsis…
        The ratio is 3 : 2 × 1.5 for the large model.
        Dose: 5 mg ÷ 2 in the morning and at night.
        Signal 15 µV over a noise floor of 2 µV.
        Line 1 · Line 2 · Line 3 are closed on Sunday.
        Angle α is 30° and angle β is 60°.
        The résumé and the cover letter go in one file.
        Table ¹ lists the samples and table ² the results.
        Mass 12 kg × 9.8 m/s² gives the force in newtons.
        Model X® ships with a 2 × 3 m carpet.
        Please read §§ 3–5 before you sign.
        Fold the sheet at ⅓ and again at ⅔ of its length.
        Chapter 7 ¦ Appendix B ¦ Index
        A 10 × 15 photo costs less than a 13 × 18 one.
        Entrance fee: £8 · students £5 · children free.
        """

    static let french = """
        Le café de la gare ouvre à sept heures du matin.
        Elle a déjà réservé une table près de la fenêtre.
        Où est-ce que tu as mis les clés de la voiture ?
        Nous étions très fatigués après ce long voyage.
        Il faut espérer que l'été sera moins chaud cette année.
        La forêt était silencieuse, à peine troublée par le vent.
        Mon frère préfère le thé au café, surtout le soir.
        Ça ne coûte presque rien, mais ça dépanne bien.
        Noël approche et les enfants préparent leurs lettres.
        Le maître d'hôtel nous a proposé un menu dégustation.
        Elle a reçu un bouquet de fleurs fraîchement coupées.
        L'élève a répondu à toutes les questions sans hésiter.
        Voilà pourquoi nous avons décidé de rester à la maison.
        Le théâtre municipal présente une pièce de Molière.
        À quelle heure le musée ferme-t-il le dimanche ?
        Cette année, la récolte a été meilleure que prévu.
        Je me suis réveillé tôt pour voir le lever du soleil.
        La boulangère connaît le prénom de tous ses clients.
        Un vieux château domine la vallée depuis des siècles.
        Ils ont traversé la rivière à pied, là où l'eau est basse.
        Le garçon a oublié son cahier sur le siège du bus.
        Après le dîner, nous avons joué aux cartes jusqu'à minuit.
        Il pleut depuis trois jours et la route est inondée.
        Sa grand-mère lui a appris à faire la pâte brisée.
        L'île est reliée au continent par un pont très étroit.
        Tu devrais goûter cette crème brûlée, elle est délicieuse.
        Le médecin lui a conseillé de marcher une heure par jour.
        Les élèves ont visité l'usine où l'on fabrique le papier.
        Elle s'est assise au bord du lac pour lire tranquillement.
        Le marché de Noël attire des visiteurs de toute la région.
        Août est le mois le plus calme dans ce quartier.
        On a fêté son anniversaire dans un petit bistrot du coin.
        La maïs pousse bien dans cette terre légère.
        Il a rêvé d'un pays où il ne ferait jamais froid.
        Les fenêtres donnent sur une cour pavée et fleurie.
        Je préférerais partir avant que la nuit ne tombe.
        Une tempête a arraché plusieurs arbres du parc.
        Le président a prononcé un discours très bref.
        Cette mélodie me rappelle les étés de mon enfance.
        Où que tu ailles, n'oublie pas d'écrire à ta mère.
        """

    static let german = """
        Wir fahren morgen früh mit dem Zug nach München.
        Die Straße war wegen eines Unfalls gesperrt.
        Könntest du mir bitte das Salz herüberreichen?
        Im Frühling blühen die Bäume im ganzen Tal.
        Er hat die Prüfung beim ersten Versuch bestanden.
        Das Mädchen trägt einen grünen Mantel und eine Mütze.
        Über den Bergen zog ein schweres Gewitter auf.
        Die Bäckerei öffnet schon um sechs Uhr morgens.
        Ich würde gern ein Stück Käsekuchen bestellen.
        Unsere Nachbarn haben einen großen Garten hinter dem Haus.
        Für das Wochenende ist schönes Wetter angesagt.
        Die Kinder spielen draußen, bis es dunkel wird.
        Sie hört am liebsten klassische Musik beim Arbeiten.
        Der Schlüssel hängt neben der Tür an einem Haken.
        Wir müssen noch die Fahrkarten für die Fähre kaufen.
        Das Gebäude wurde im letzten Jahrhundert errichtet.
        Er erzählte eine Geschichte über einen mutigen Jäger.
        Die Größe des Zimmers reicht für zwei Betten.
        Am Bahnhof gibt es ein kleines Café mit gutem Kaffee.
        Die Lösung der Aufgabe steht auf der nächsten Seite.
        Mein Großvater pflegte jeden Abend spazieren zu gehen.
        Die Brücke über den Fluss wird gerade erneuert.
        Könnten Sie mir sagen, wo die Bibliothek ist?
        Das Geschäft schließt heute ausnahmsweise früher.
        Sie hat sich für den höheren Lehrgang angemeldet.
        Der Zug hat wegen des Schnees zwanzig Minuten Verspätung.
        Im Kühlschrank ist noch ein Rest Gemüsesuppe.
        Er übt täglich eine Stunde auf dem Klavier.
        Die Vögel ziehen im Herbst in den Süden.
        Das Fußballspiel fängt um halb acht an.
        Ihre Tochter studiert Geschichte in Tübingen.
        Wir haben die Wände in einem hellen Grün gestrichen.
        Der Bürgermeister eröffnete das Fest mit einer kurzen Rede.
        Bitte füllen Sie das Formular vollständig aus.
        Die Äpfel aus dem eigenen Garten schmecken am besten.
        Er kümmert sich um die Pflanzen, während wir verreist sind.
        Das Märchen handelt von einem König und seinen drei Söhnen.
        Die Tür klemmt, man muss kräftig dagegen drücken.
        Zum Frühstück gibt es Brötchen, Käse und Honig.
        Der Künstler stellt seine Gemälde in Köln aus.
        """

    static let spanish = """
        Mañana iremos a la playa si no llueve.
        El niño perdió su balón en el jardín del vecino.
        ¿Dónde está la estación de autobuses más cercana?
        Mi abuela prepara el mejor café de toda la región.
        Ella estudió música en una pequeña ciudad del sur.
        El año pasado visitamos a nuestros tíos en Málaga.
        ¡Qué sorpresa encontrarte aquí después de tanto tiempo!
        La señora de la panadería siempre nos saluda con cariño.
        Él todavía no sabe si podrá venir a la reunión.
        Compré un paraguas porque el cielo estaba muy gris.
        Los niños jugaban en la plaza hasta que anocheció.
        Necesito un bolígrafo y una hoja para apuntar la dirección.
        El tren llegó con media hora de retraso por la niebla.
        Me gustaría aprender a cocinar platos típicos de aquí.
        La montaña estaba cubierta de nieve hasta la cima.
        ¿Cuántos años tiene tu hermano pequeño?
        El médico le recomendó descansar durante una semana.
        Esta canción me recuerda los veranos de mi niñez.
        Pasamos la tarde paseando por el casco antiguo.
        El pingüino es un ave que no puede volar.
        Mi compañero de piso toca la guitarra por las noches.
        La reunión empezará a las diez en punto.
        Había un pequeño río detrás de la casa de mis padres.
        El dueño del restaurante nos invitó al postre.
        Aún no he terminado de leer el último capítulo.
        Los árboles del parque pierden sus hojas en otoño.
        ¿Podría decirme cómo llegar al ayuntamiento?
        El espectáculo comenzó con un número de acrobacia.
        Ella sueña con abrir una librería junto al mar.
        El camión bloqueó la calle durante toda la mañana.
        Nuestro equipo ganó el partido en el último minuto.
        Hace falta más azúcar para que el pastel quede dulce.
        El jardín botánico cierra los lunes por la tarde.
        Mi tía vive en un pueblo cerca de la frontera.
        La película duró casi tres horas, pero valió la pena.
        Él se despertó temprano para ver salir el sol.
        Pedí una ración de jamón y un vaso de agua fría.
        El inglés y el español son los idiomas más útiles aquí.
        La exposición reúne obras de varios pintores jóvenes.
        ¡Ojalá el próximo año podamos viajar juntos!
        """

    static let portuguese = """
        Amanhã vamos à praia se não chover.
        A menina esqueceu o caderno em cima da mesa.
        Onde fica a estação de comboios mais próxima?
        O meu avô gosta de tomar café depois do almoço.
        Não sei se ele vem à reunião desta tarde.
        A cidade é conhecida pelas suas pontes antigas.
        Você já provou o pão de queijo daquela padaria?
        Os alunos fizeram uma exposição sobre a história local.
        Ela trabalha numa livraria perto da praça principal.
        O autocarro chegou atrasado por causa do trânsito.
        Comprei maçãs, pêssegos e um pouco de açúcar.
        A canção fala de um rapaz que partiu para longe.
        Nós moramos no último andar de um prédio antigo.
        O médico disse que é preciso descansar mais.
        Há um jardim muito bonito atrás da biblioteca.
        A minha irmã estuda línguas na universidade.
        O verão passado foi o mais quente dos últimos anos.
        Vocês querem jantar connosco no sábado à noite?
        A estrada estava cortada devido às obras.
        Ele aprendeu a tocar violão com o tio.
        O comboio para Lisboa parte às oito e meia.
        A avó contava histórias à lareira nas noites frias.
        Preciso de um guarda-chuva porque o céu está cinzento.
        O mercado abre cedo e fecha ao meio-dia.
        As crianças brincavam no pátio até escurecer.
        O pintor expôs os seus quadros numa galeria do centro.
        Ainda não acabei de ler o último capítulo.
        A ponte sobre o rio foi construída há cem anos.
        Gostaria de experimentar a sobremesa da casa.
        O jogo começa às nove, não te atrases.
        A reunião foi adiada para a próxima semana.
        Os pássaros voam para o sul quando chega o outono.
        Ela sonha em abrir um pequeno café junto ao mar.
        O vizinho ofereceu-nos laranjas do seu pomar.
        A exposição reúne obras de vários artistas jovens.
        Tomámos o pequeno-almoço na varanda, ao sol.
        O irmão dele é engenheiro e vive em São Paulo.
        A lição de hoje é sobre os rios da região.
        Não há pão fresco depois das seis da tarde.
        O espetáculo terminou com uma longa ovação.
        """

    /// Every line of the samples that are not Vietnamese.
    static let foreignLines: [String] = [englishWithSigns, french, german, spanish, portuguese]
        .flatMap { $0.split(separator: "\n").map(String.init) }

    static let vietnamese: [String] = [ProseTests.prose, notice, letter]
}
