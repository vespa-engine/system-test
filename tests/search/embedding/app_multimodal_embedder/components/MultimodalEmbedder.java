// Copyright Vespa.ai. All rights reserved.
package ai.vespa.test;

import com.yahoo.language.process.Embedder;
import com.yahoo.tensor.Tensor;
import com.yahoo.tensor.TensorType;

import java.util.List;
import java.util.Set;

/**
 * An embedder which embeds a text, an image, or both into one embedding.
 * It returns the length of the text in the first cell,
 * and 100 plus the number of bytes of the image in the second cell.
 * A part which the input does not have gives 0.
 *
 * @author glebashnik
 */
public class MultimodalEmbedder implements Embedder {

    @Override
    public Set<Set<Modality>> supportedModalities() {
        return Set.of(Set.of(Modality.TEXT), Set.of(Modality.IMAGE), Set.of(Modality.TEXT, Modality.IMAGE));
    }

    @Override
    public List<Integer> embed(String text, Context context) {
        throw new UnsupportedOperationException("This embedder only embeds into a tensor");
    }

    @Override
    public Tensor embed(String text, Context context, TensorType tensorType) {
        return embed(Input.of(text), context, tensorType);
    }

    @Override
    public Tensor embed(Input input, Context context, TensorType tensorType) {
        int textCell = input.text().map(String::length).orElse(0);
        int imageCell = input.image().map(i -> 100 + i.data().remaining()).orElse(0);
        return Tensor.from(tensorType, "[" + textCell + ", " + imageCell + ", 0, 0]");
    }

}
